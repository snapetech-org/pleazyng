"""Stage pinned game clients without installing their titles or overwriting the player."""
import hashlib
import json
from pathlib import Path, PurePosixPath
import stat
import subprocess
import sys
import tarfile
import tempfile
import zipfile

from prepare import LOCK

CLIENTS = LOCK["streaming"]
SELF = bytes.fromhex("4f153d1d")
RUNTIME = {"steam": "e6ff45d16adf687855cc3b33b0c8a4132b6504360b221e0a34c7e99fb3ba0036",
           "moonlight": "48427d4447d9b8cfa344d0f191ea8cc29ee9a25a60628180e50d161b0ca9b575"}


def download(info, field, directory):
    asset = info[field]
    path = directory / asset["name"]
    url = f"https://github.com/{info['repository']}/releases/download/{info['release']}/{path.name}"
    subprocess.run(["curl", "--proto", "=https", "--proto-redir", "=https", "-fsSL", "--retry", "4",
                    "--max-filesize", str(asset["bytes"]), "-o", path, url], check=True)
    with path.open("rb") as stream:
        if path.stat().st_size != asset["bytes"] or hashlib.file_digest(stream, "sha256").hexdigest() != asset["sha256"]:
            raise ValueError(f"Wrong {path.name} digest or size")
    return path


def extract_client(name, archive, output):
    title = Path(CLIENTS[name]["app"]["name"]).stem
    seen = set()
    with zipfile.ZipFile(archive) as z:
        if len(z.infolist()) > 2048 or sum(f.file_size for f in z.infolist()) > 256 * 1024**2:
            raise ValueError("Unexpected streaming bundle size")
        for entry in z.infolist():
            path = PurePosixPath(entry.filename)
            if (not path.parts or path.is_absolute() or ".." in path.parts or "\\" in entry.filename
                    or stat.S_ISLNK(entry.external_attr >> 16)):
                raise ValueError("Unsafe client path")
            if entry.is_dir():
                continue
            if path.parts[0] == title:
                path = path.relative_to(title)
            key = path.as_posix()
            if key in seen:
                raise ValueError("Duplicate client entry")
            seen.add(key)
            if key == "sce_sys/param.json":
                if json.loads(z.read(entry))["titleId"] != title:
                    raise ValueError("Unexpected client identity")
                continue
            if key == "sce_module/libc.prx":
                if hashlib.sha256(z.read(entry)).hexdigest() != RUNTIME[name]:
                    raise ValueError("Unknown client runtime")
                continue
            if key == "eboot.bin":
                path = PurePosixPath(name + ".bin")
            elif name == "moonlight" and path.parts[0] == "assets" and key != "assets/banner.txt":
                if path.suffix.lower() not in {".wav", ".huifont", ".txt", ".json", ".png", ".bin"} and path.name != "SHA256SUMS":
                    raise ValueError(f"Unexpected asset {key}")
            else:
                # No companion tile, runtime, self-test assets or install utilities.
                continue
            data = z.read(entry)
            if key == "eboot.bin" and (not data.startswith(SELF) or len(data) < 100000):
                raise ValueError("Invalid streaming client executable")
            target = output / path
            target.parent.mkdir(exist_ok=True, parents=True)
            with target.open("xb") as f:
                f.write(data)
        if not {"eboot.bin", "sce_module/libc.prx", "sce_sys/param.json"} <= seen:
            raise ValueError(f"Missing original {name} files")
        if name == "moonlight" and not {"assets/fonts/inter-regular.huifont", "assets/app-param.json"} <= seen:
            raise ValueError("Missing Moonlight UI assets")


def sources(name, info, temp, output, src):
    repo = temp / name

    def git(*args):
        return subprocess.check_output(["git", "-C", repo, *args])

    repo.mkdir()
    git("init", "-q")
    git("fetch", "--no-tags", "--depth=1", f"https://github.com/{info['repository']}.git", info["revision"])
    git("checkout", "-q", "--detach", "FETCH_HEAD")
    if git("rev-parse", "HEAD").decode().strip() != info["revision"]:
        raise ValueError("Wrong client source")
    notices = output / "assets/licenses/pleazyng" / name
    notices.mkdir(parents=True)
    for file in ("LICENSE", "THIRD_PARTY_NOTICES.md"):
        (notices / file).write_bytes((repo / file).read_bytes())
    if name == "moonlight":
        download(info, "source", src)
    else:
        git("-c", "protocol.allow=never", "-c", "protocol.https.allow=always",
            "submodule", "update", "--init", "--recursive", "--depth=1")
        files = git("ls-files", "--recurse-submodules", "-z").decode().strip("\0").split("\0")
        with tarfile.open(src / "steam-source.tar.gz", "w:gz", compresslevel=3) as tar:
            for file in sorted(files):
                path = repo / file
                if ".git" in path.parts or path.name == ".env" or not path.resolve().is_relative_to(repo):
                    raise ValueError(f"Invalid source path {file}")
                tar.add(path, arcname="steam/" + file, recursive=False)


def protocol_sources(archive, target, prefixes):
    # Only the libraries and adapters linked into the native process. Never
    # extract another project's binaries, paths outside the tree or symlinks.
    target.mkdir(parents=True)
    total = 0
    with tarfile.open(archive, "r|gz") as tar:
        for member in tar:
            parts = PurePosixPath(member.name).parts
            if len(parts) < 2 or not member.isfile():
                continue
            if ".." in parts or "/" in parts or "\\" in member.name:
                raise ValueError("Unsafe protocol source path")
            path = PurePosixPath(*parts[1:])
            if not any(path.is_relative_to(prefix) for prefix in prefixes):
                continue
            total += member.size
            if total > 200 * 1024**2:
                raise ValueError("Invalid protocol source size")
            dest = target / path
            dest.parent.mkdir(exist_ok=True, parents=True)
            with tar.extractfile(member) as stream, dest.open("xb") as out:
                out.write(stream.read())
            if member.mode & 0o111:
                dest.chmod(0o755)
    if not (target / "third_party").is_dir():
        raise ValueError("Missing streaming dependencies")


def stage(tree):
    output, src = tree / "streaming", tree / "streaming-source"
    output.mkdir()
    src.mkdir()
    with tempfile.TemporaryDirectory() as tmp:
        for name, info in CLIENTS.items():
            sources(name, info, Path(tmp), output, src)
            extract_client(name, download(info, "app", Path(tmp)), output)
    protocol_sources(src / CLIENTS["moonlight"]["source"]["name"], tree / "third_party/sunshine",
                     ("src/gamestream", "src/moonlight_wol.cpp", "include", "platform/ps5",
                      "third_party/moonlight-common-c", "third_party/mbedtls", "third_party/opus"))
    protocol_sources(src / "steam-source.tar.gz", tree / "third_party/steam",
                     ("src", "platform/ps5", "patches/ihslib", "third_party/ihslib", "third_party/protobuf-c"))
    for file in (output / "assets").rglob("*"):
        if file.is_file() and (tree / "projects/evoplayer" / file.relative_to(output)).exists():
            raise ValueError(f"Streaming asset would replace a player asset: {file.name}")
    for p in (output / "moonlight.bin", output / "steam.bin"):
        print(f"{p.name} {p.stat().st_size} bytes")


if __name__ == "__main__":
    stage(Path(sys.argv[1]))
