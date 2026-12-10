#!/usr/bin/env python3
"""Build the Apple DV runtime included in every ordinary app package.

The implementation is loaded only when Settings requests it on a supported OS.
The small API framework retains the app's older deployment floor. All source
packages are pinned before resolution; compilation never implies qualification.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path
import platform
import shutil
import signal
import subprocess
import tempfile

import apple_runtime_abi
from build_adapters import verify_swift_pins

ROOT = Path(__file__).resolve().parents[2]
AETHER_XCODE26_PATCH = ROOT / "tools/dv-engine/patches/aether-xcode26-swift62.patch"
ADAPTER_LOCK = ROOT / "tools/dv-engine/adapters.lock.json"


def runtime_recipe_sha256() -> str:
    files = [Path(__file__), Path(apple_runtime_abi.__file__), AETHER_XCODE26_PATCH,
             ROOT / "scripts/apple/macho_size.py", apple_runtime_abi.EXPORTS_FILE,
             ROOT / "native/dv/apple/Package.swift", ROOT / "shared/apple/DVRuntimeAPI/Package.swift"]
    files += list((ROOT / "native/dv/apple/Sources").rglob("*.swift"))
    files += list((ROOT / "shared/apple/DVRuntimeAPI/Sources").rglob("*.swift"))
    digest = hashlib.sha256()
    # macOS exposes temporary directories through the /tmp symlink while
    # Path.resolve() returns the canonical /private/tmp path. Normalize every
    # input before making its path relative to ROOT so Xcode Run Script builds
    # work from either spelling of the same checkout.
    for path in sorted(item.resolve() for item in files):
        digest.update(str(path.relative_to(ROOT)).encode() + b"\0" + path.read_bytes() + b"\0")
    return digest.hexdigest()


def product_frameworks(products: Path) -> list[Path]:
    # The target-owned runtime is at the product root; SwiftPM's dynamic
    # dependencies are in PackageFrameworks. Its static implementation archive
    # is a link input, never an embeddable framework.
    by_name = {}
    for folder in (products, products / "PackageFrameworks"):
        for source in folder.glob("*.framework"):
            if source.name in ("PlezyNGDVBuild.framework", "PlezyNGDVRuntimeImplementation.framework"):
                continue
            if source.name in by_name and by_name[source.name].resolve() != source.resolve():
                raise ValueError(f"duplicate Apple runtime framework product: {source.name}")
            by_name[source.name] = source
    return [by_name[name] for name in sorted(by_name)]


def framework_binary(framework: Path) -> Path:
    binary = framework / framework.stem
    if not binary.is_file():
        raise ValueError(f"missing Apple framework executable: {framework.name}")
    return binary


def verify_product_abi(products: Path, configuration: str) -> dict:
    binaries = [framework_binary(path) for path in product_frameworks(products)]
    matches = [path for path in binaries if path.name == apple_runtime_abi.RUNTIME]
    if len(matches) != 1:
        raise ValueError("expected exactly one Apple DV runtime executable")
    return apple_runtime_abi.verify_runtime(matches[0], binaries, release=configuration == "Release")


def run(args, *, cwd=None, env=None):
    subprocess.run(list(map(str, args)), cwd=cwd, env=env, check=True)


def apply_aether_xcode26_patch(work: Path) -> bool:
    checkouts = work / "SourcePackages/checkouts"
    if not checkouts.is_dir():
        return False
    matches = [path for path in checkouts.iterdir() if path.name.lower() == "aetherengine"]
    if len(matches) != 1:
        return False
    checkout = matches[0]
    reverse = subprocess.run(
        ["git", "apply", "--reverse", "--check", AETHER_XCODE26_PATCH],
        cwd=checkout, check=False, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
    )
    if reverse.returncode == 0:
        return True
    run(["git", "apply", "--check", AETHER_XCODE26_PATCH], cwd=checkout)
    run(["git", "apply", AETHER_XCODE26_PATCH], cwd=checkout)
    return True


def build_runtime(common, work: Path, architectures: list[str], env):
    command = common + [
        "ARCHS=" + " ".join(architectures), "ONLY_ACTIVE_ARCH=NO",
        "CODE_SIGNING_ALLOWED=NO", "build",
    ]
    patched = apply_aether_xcode26_patch(work)
    for attempt in range(3):
        try:
            run(command, cwd=work, env=env)
        except subprocess.CalledProcessError as error:
            if not patched:
                patched = apply_aether_xcode26_patch(work)
            package_abort = error.returncode in (-signal.SIGABRT, 128 + signal.SIGABRT)
            if attempt == 2 or (not patched and not package_abort):
                raise
            shutil.rmtree(work / "DerivedData", ignore_errors=True)
            continue
        if patched:
            return
        patched = apply_aether_xcode26_patch(work)
        if not patched:
            raise ValueError("AetherEngine checkout missing after the locked package build")
        shutil.rmtree(work / "DerivedData", ignore_errors=True)
    raise AssertionError("unreachable")


def build_environment(base=None):
    # A Run Script exports the enclosing app's resolved build settings. In
    # particular, EXECUTABLE_DEBUG_DYLIB_PATH makes every nested package target
    # link the same app dylib. Start with execution/network settings only; Xcode
    # must resolve product, compiler, SDK and signing settings for its own graph.
    base = os.environ if base is None else base
    allowed = {
        "HOME", "PATH", "USER", "LOGNAME", "SHELL", "TMPDIR", "LANG",
        "DEVELOPER_DIR", "SSH_AUTH_SOCK", "XDG_CACHE_HOME",
        "HTTP_PROXY", "HTTPS_PROXY", "ALL_PROXY", "NO_PROXY",
        "http_proxy", "https_proxy", "all_proxy", "no_proxy",
        "SSL_CERT_FILE", "SSL_CERT_DIR", "CURL_CA_BUNDLE",
    }
    env = {key: value for key, value in base.items()
           if key in allowed or key.startswith(("LC_", "GIT_"))}
    # System Git runs LFS smudge inside Xcode's package fetch. Keep this scoped
    # to child processes, without changing the enclosing app's environment or
    # the authenticated developer's global Git configuration.
    config = {
        "filter.lfs.process": "git-lfs filter-process",
        "filter.lfs.required": "true",
        "filter.lfs.smudge": "git-lfs smudge -- %f",
        "filter.lfs.clean": "git-lfs clean -- %f",
    }
    start = int(env.get("GIT_CONFIG_COUNT", "0"))
    env["GIT_CONFIG_COUNT"] = str(start + len(config))
    for index, (key, value) in enumerate(config.items(), start=start):
        env[f"GIT_CONFIG_KEY_{index}"] = key
        env[f"GIT_CONFIG_VALUE_{index}"] = value
    return env


def build(work: Path, sdk: str, configuration: str, architectures: list[str]) -> Path:
    if platform.system() != "Darwin":
        raise ValueError("Apple runtime builds require macOS and Xcode 27")
    for tool in ("xcodegen", "xcodebuild", "git-lfs"):
        if not shutil.which(tool):
            raise ValueError(f"missing required Apple build tool: {tool}")
    # Task-owned APFS storage also owns package checkout and DerivedData. Never
    # allow Xcode to spill into its global DerivedData directory or onto NFS.
    work.mkdir(parents=True, exist_ok=True)
    recipe = runtime_recipe_sha256()
    recipe_file = work / "runtime-recipe.sha256"
    if not recipe_file.is_file() or recipe_file.read_text().strip() != recipe:
        # A previous graph put the runtime itself in PackageFrameworks. Do not
        # let that stale dynamic product survive beside the new target-owned
        # framework, or reuse compilation products after implementation edits.
        shutil.rmtree(work / "DerivedData", ignore_errors=True)
    recipe_file.write_text(recipe + "\n")
    sdk_platform, floor, destination = {
        "macosx": ("macOS", "15.0", "generic/platform=macOS"),
        "iphoneos": ("iOS", "18.0", "generic/platform=iOS"),
        "iphonesimulator": ("iOS", "18.0", "generic/platform=iOS Simulator"),
        "appletvos": ("tvOS", "18.0", "generic/platform=tvOS"),
        "appletvsimulator": ("tvOS", "18.0", "generic/platform=tvOS Simulator"),
    }[sdk]
    lock = json.loads(ADAPTER_LOCK.read_text())
    aether = lock["sources"]["aether"]
    pins = list(aether["swift_pins"]) + [{
        "identity": "aetherengine", "kind": "remoteSourceControl",
        "location": aether["url"], "state": {"revision": aether["commit"]},
    }]
    (work / "BuildAnchor.swift").write_text("import PlezyNGDVRuntimeImplementation\n")
    spec = {
        "name": "PlezyNGDVRuntimeBuild",
        "packages": {"Runtime": {"path": str(ROOT / "native/dv/apple")}},
        "settings": {"base": {
            "SWIFT_VERSION": "5.0", "GENERATE_INFOPLIST_FILE": "YES",
            "CODE_SIGNING_ALLOWED": "NO", "SKIP_INSTALL": "NO",
        }},
        "targets": {"PlezyNGDVRuntime": {
            "type": "framework", "platform": sdk_platform, "deploymentTarget": floor,
            "sources": ["BuildAnchor.swift"],
            "dependencies": [{"package": "Runtime", "product": "PlezyNGDVRuntimeImplementation"}],
            "settings": {"base": {
                "PRODUCT_BUNDLE_IDENTIFIER": "org.snapetech.PlezyNGDVRuntime",
                "CURRENT_PROJECT_VERSION": "1",
                "MARKETING_VERSION": "1.0",
                "DEAD_CODE_STRIPPING": "YES",
                "SWIFT_INSTALL_OBJC_HEADER": "NO",
                # These symbols pull the implementation out of the static
                # archive even though the host resolves them with dlsym.
                "OTHER_LDFLAGS": ["$(inherited)", *[
                    f"-Wl,-u,{name}" for name in sorted(apple_runtime_abi.required_exports())]],
            }, "configs": {"Release": {
                # Target-owned: never pass this through SwiftPM linkerSettings,
                # which can impart it to the separate shared API framework.
                "EXPORTED_SYMBOLS_FILE": str(apple_runtime_abi.EXPORTS_FILE),
            }}},
        }},
    }
    spec_path = work / "project.json"
    spec_path.write_text(json.dumps(spec, indent=2) + "\n")
    env = build_environment()
    run(["xcodegen", "generate", "--spec", spec_path, "--project", work], env=env)
    project = work / "PlezyNGDVRuntimeBuild.xcodeproj"
    resolved = project / "project.xcworkspace/xcshareddata/swiftpm/Package.resolved"
    resolved.parent.mkdir(parents=True, exist_ok=True)
    if not resolved.exists():
        resolved.write_text(json.dumps({"pins": pins, "version": 2}, indent=2) + "\n")
    verify_swift_pins(resolved, pins, required=aether["swift_required_pins"] + ["aetherengine"])
    common = [
        "xcodebuild", "-project", project, "-scheme", "PlezyNGDVRuntime",
        "-configuration", configuration, "-sdk", sdk, "-destination", destination,
        "-derivedDataPath", work / "DerivedData", "-clonedSourcePackagesDirPath", work / "SourcePackages",
        # This xcodebuild runs inside the app's outer Xcode build. Keep its
        # SwiftPM repository access isolated from Xcode's shared user cache,
        # which can be pruned while concurrent hosted Apple jobs are running.
        "-disablePackageRepositoryCache", "-scmProvider", "system", "-disableAutomaticPackageResolution",
        "-onlyUsePackageVersionsFromResolvedFile", "-jobs", "2",
    ]
    if configuration == "Release":
        # The separately invoked package build does not inherit Runner's
        # optimization settings. Keep all DV/FEL traits and binary dependencies
        # while optimizing its Swift orchestration code for space.
        common.append("SWIFT_OPTIMIZATION_LEVEL=-Osize")
    # The build loads the checked-in Package.resolved under
    # -onlyUsePackageVersionsFromResolvedFile. A separate nested resolve action
    # reliably aborts inside Xcode 26's package-graph model and is redundant.
    build_runtime(common, work, architectures, env)
    verify_swift_pins(resolved, pins, required=aether["swift_required_pins"] + ["aetherengine"])
    products = work / "DerivedData/Build/Products"
    # Keep only products for the requested SDK/configuration; never pick a
    # matching intermediate generated by a previous SDK build.
    folder = configuration if sdk == "macosx" else configuration + "-" + sdk
    product_root = products / folder
    matches = list(product_root.glob("**/PlezyNGDVRuntime.framework"))
    if len(matches) != 1:
        raise ValueError(f"expected exactly one built runtime framework, found {matches}")
    abi = verify_product_abi(product_root, configuration)
    # Keep upstream notices beside the bundled binaries and their exact pins.
    notices = product_root / "PlezyNGDVRuntime-Licenses"
    notices.mkdir(exist_ok=True)
    for name in ("AetherEngine", "FFmpegBuild", "LibDovi"):
        checkout = work / "SourcePackages/checkouts" / name
        if not checkout.exists():
            matches = [p for p in (work / "SourcePackages/checkouts").iterdir() if p.name.lower() == name.lower()]
            if len(matches) != 1:
                raise ValueError(f"missing pinned source checkout for notices: {name}")
            checkout = matches[0]
        files = [p for p in checkout.iterdir() if p.is_file() and p.name.upper().startswith(("LICENSE", "COPYING", "NOTICE"))]
        if not files:
            raise ValueError(f"missing upstream license notice: {name}")
        for source in files:
            target = notices / (name + "-" + source.name)
            # SwiftPM checkouts can be read-only. Replace our previous copy
            # so incremental app builds do not fail on its inherited mode.
            target.unlink(missing_ok=True)
            shutil.copyfile(source, target)
    provenance = {
        "schema_version": 2, "abi_version": 1, "sdk": sdk, "configuration": configuration,
        "architectures": architectures, "aether_commit": aether["commit"],
        "aether_compatibility_patch": "fa8cc48b93a5b9c83367bf4fb3d731fb3862a177",
        "traits": ["DualLayerDolbyVision"], "activation": "runtime-settings-automatic-with-fallback",
        "qualification": "unqualified", "pins": pins,
        "lock_sha256": hashlib.sha256(ADAPTER_LOCK.read_bytes()).hexdigest(),
        "recipe_sha256": recipe, "linkage": abi,
    }
    (product_root / "PlezyNGDVRuntime.provenance.json").write_text(json.dumps(provenance, indent=2) + "\n")
    return product_root


def make_framework_writable(target: Path) -> None:
    """Make only our copied framework signable; never follow bundle symlinks."""
    if target.is_symlink() or not target.is_dir():
        raise ValueError("expected an owned copied framework directory")
    for path in [target, *target.rglob("*")]:
        if not path.is_symlink():
            path.chmod(path.stat().st_mode | 0o200)


def prune_compile_metadata(framework: Path) -> list[dict]:
    """Remove headers/module interfaces from an owned Release copy, not resources."""
    roots = [framework]
    versions = framework / "Versions"
    if versions.is_dir() and not versions.is_symlink():
        roots += [path for path in versions.iterdir() if path.is_dir() and not path.is_symlink()]
    removed = []
    for root in roots:
        for name in ("Headers", "PrivateHeaders", "Modules"):
            path = root / name
            if path.is_symlink():
                removed.append({"path": str(path.relative_to(framework.parent)), "bytes": 0})
                path.unlink()
            elif path.is_dir():
                size = sum(item.stat().st_size for item in path.rglob("*")
                           if not item.is_symlink() and item.is_file())
                removed.append({"path": str(path.relative_to(framework.parent)), "bytes": size})
                shutil.rmtree(path)
    return removed


def embed(products: Path, frameworks: Path, resources: Path, *, sign: bool = True) -> None:
    frameworks.mkdir(parents=True, exist_ok=True)
    resources.mkdir(parents=True, exist_ok=True)
    provenance_name = "PlezyNGDVRuntime.provenance.json"
    provenance = json.loads((products / provenance_name).read_text())
    metadata = {item["path"]: item for item in provenance.get("compile_metadata_removed", [])}
    # Binary package dependencies and the API travel beside the runtime.
    sources = product_frameworks(products)
    copied = []
    for source in sorted(sources):
        target = frameworks / source.name
        if target.exists():
            make_framework_writable(target)
            shutil.rmtree(target)
        shutil.copytree(source, target, symlinks=True)
        make_framework_writable(target)
        if provenance.get("configuration") == "Release":
            for item in prune_compile_metadata(target):
                metadata[item["path"]] = item
        copied.append(target)
    for source in products.glob("*.bundle"):
        target = resources / source.name
        if target.exists():
            shutil.rmtree(target)
        shutil.copytree(source, target, symlinks=True)
    notice_source = products / "PlezyNGDVRuntime-Licenses"
    notice_target = resources / notice_source.name
    if notice_target.exists():
        shutil.rmtree(notice_target)
    shutil.copytree(notice_source, notice_target)
    provenance["compile_metadata_removed"] = [metadata[key] for key in sorted(metadata)]
    provenance["compile_metadata_bytes_removed"] = sum(item["bytes"] for item in metadata.values())
    provenance_target = resources / provenance_name
    provenance_target.unlink(missing_ok=True)
    provenance_target.write_text(json.dumps(provenance, indent=2) + "\n")
    if not (frameworks / "PlezyNGDVRuntime.framework/PlezyNGDVRuntime").exists():
        raise ValueError("app packaging did not include the DV runtime")
    identity = os.environ.get("EXPANDED_CODE_SIGN_IDENTITY")
    if sign and os.environ.get("CODE_SIGNING_ALLOWED") != "NO" and identity:
        for target in copied:
            run(["codesign", "--force", "--sign", identity, "--preserve-metadata=identifier,entitlements", target])


def stage_runtime(stage: Path, sdk: str, configuration: str, architectures: list[str]) -> None:
    stage.mkdir(mode=0o700)
    with tempfile.TemporaryDirectory(prefix="apple-dv-build-", dir=stage.parent) as work:
        products = build(Path(work), sdk, configuration, architectures)
        embed(products, stage, stage, sign=False)


def verify_staged_runtime(stage: Path, sdk: str, configuration: str, architectures: list[str]) -> None:
    provenance_path = stage / "PlezyNGDVRuntime.provenance.json"
    if stage.is_symlink() or provenance_path.is_symlink() or not provenance_path.is_file():
        raise ValueError("Apple DV runtime staging provenance is missing")
    provenance = json.loads(provenance_path.read_text())
    if (provenance.get("sdk") != sdk or provenance.get("configuration") != configuration
            or sorted(provenance.get("architectures", [])) != sorted(architectures)
            or provenance.get("lock_sha256") != hashlib.sha256(ADAPTER_LOCK.read_bytes()).hexdigest()
            or provenance.get("recipe_sha256") != runtime_recipe_sha256()):
        raise ValueError("Staged Apple DV runtime differs from the requested build")
    current = verify_product_abi(stage, configuration)
    if apple_runtime_abi.signing_stable_identity(current) != apple_runtime_abi.signing_stable_identity(
            provenance.get("linkage", {"slices": []})):
        raise ValueError("Staged Apple DV runtime differs from its linked-code receipt")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--work-dir", type=Path)
    parser.add_argument("--sdk", choices=("macosx", "iphoneos", "iphonesimulator", "appletvos", "appletvsimulator"))
    parser.add_argument("--configuration", default="Release")
    parser.add_argument("--arch", action="append")
    parser.add_argument("--stage-dir", type=Path,
                        help="Retain only embeddable products in a new directory and discard compilation scratch")
    parser.add_argument("--xcode-phase", action="store_true")
    args = parser.parse_args()
    if args.stage_dir:
        if args.xcode_phase or args.work_dir or not args.sdk:
            parser.error("--stage-dir requires --sdk and manages its own compilation scratch")
        stage_runtime(args.stage_dir.absolute(), args.sdk, args.configuration, args.arch or ["arm64"])
        print(args.stage_dir.absolute())
        return
    if args.xcode_phase:
        sdk = os.environ["PLATFORM_NAME"]
        configuration = "Debug" if os.environ.get("CONFIGURATION") == "Debug" else "Release"
        architectures = os.environ["ARCHS"].split()
        work = Path(os.environ["PROJECT_TEMP_DIR"]) / "PlezyNGDVRuntime" / sdk / configuration
    else:
        if not args.work_dir or not args.sdk:
            parser.error("--work-dir and --sdk are required outside Xcode")
        sdk, configuration, architectures, work = args.sdk, args.configuration, args.arch or ["arm64"], args.work_dir
    prebuilt = os.environ.get("PLEAZYNG_PREBUILT_APPLE_DV_RUNTIME") if args.xcode_phase else None
    if prebuilt:
        products = Path(prebuilt).absolute()
        verify_staged_runtime(products, sdk, configuration, architectures)
    else:
        products = build(work.absolute(), sdk, configuration, architectures)
    if args.xcode_phase:
        target = Path(os.environ["TARGET_BUILD_DIR"])
        embed(products, target / os.environ["FRAMEWORKS_FOLDER_PATH"], target / os.environ["UNLOCALIZED_RESOURCES_FOLDER_PATH"])
    print(products)


if __name__ == "__main__":
    main()
