"""Make the PS5 Linux portable variant without changing any desktop bundle file."""
import argparse
import hashlib
import os
from pathlib import Path
import re
import subprocess
import tarfile
import tempfile

# The console's AMD hardware cannot use these execution providers. Preserve
# OpenVINO CPU (also runs on x86 AMD), ONNX, WebGPU, VA-API and software video.
# FFmpeg links to libvpl, so even though the device has no QSV it must stay.
OMIT = {
    "lib/libopenvino_intel_gpu_plugin.so",
    "lib/libopenvino_intel_npu_plugin.so",
    "lib/gstreamer-1.0/libgstnvcodec.so",
    "lib/libgstcuda-1.0.so.0",
}
NAME = "pleazyng-ps5-linux-x64.tar.xz"


def check_deps(root):
    omitted = {Path(p).name for p in OMIT}
    for path in root.rglob("*"):
        if path.relative_to(root).as_posix() in OMIT:
            continue
        if path.is_symlink():
            if path.resolve().name in omitted:
                raise ValueError(f"{path} points at a removed dependency")
            continue
        if not path.is_file():
            continue
        with path.open("rb") as fh:
            if fh.read(4) != b"\x7fELF":
                continue
        out = subprocess.check_output(["readelf", "-dW", path], text=True, env=dict(os.environ, LC_ALL="C"))
        needed = set(re.findall(r"\(NEEDED\).*?\[([^]]+)\]", out))
        if needed & omitted:
            raise ValueError(f"{path} requires {needed & omitted}")


def fingerprint(f):
    return hashlib.file_digest(f, "sha256").digest()


def verify(root, archive):
    expected = {p.relative_to(root).as_posix() for p in root.rglob("*") if p.is_file() or p.is_symlink()} - OMIT
    seen = set()
    with tarfile.open(archive, "r|xz") as tar:
        for item in tar:
            if item.isdir():
                continue
            name = item.name.removeprefix("./")
            if name not in expected or name in seen:
                raise ValueError("Unexpected member: " + name)
            path = root / name
            if item.islnk():
                # Only accept a hard link to a previously verified regular file
                # with the very same device and inode in the desktop bundle.
                target = item.linkname.removeprefix("./")
                if (target not in seen or path.is_symlink() or (root / target).is_symlink()
                        or not path.samefile(root / target)):
                    raise ValueError("Unexpected hard link: " + name)
                seen.add(name)
                continue
            seen.add(name)
            if path.is_symlink():
                if not item.issym() or item.linkname != os.readlink(path):
                    raise ValueError("Changed link: " + name)
                continue
            if not item.isfile() or item.mode & 0o777 != path.stat().st_mode & 0o777:
                raise ValueError("Changed file type or mode: " + name)
            with path.open("rb") as original, tar.extractfile(item) as packed:
                if fingerprint(original) != fingerprint(packed):
                    raise ValueError("Content mismatch: " + name)
    if expected != seen:
        raise ValueError(f"Missing files: {expected - seen}")
    print(f"Verified {len(seen)} files and links against the original bundle")


def package(root, target):
    root = root.resolve()
    target = target.resolve()
    if target.is_relative_to(root):
        raise ValueError("Write the package outside its source directory")
    for name in ("pleazyng", "pleazyng.sh", "pleazyng-ps5.sh"):
        if not (root / name).is_file() or not os.access(root / name, os.X_OK):
            raise ValueError("Missing executable: " + name)
    for name in ("lib/libapp.so", "lib/libflutter_linux_gtk.so", "lib/libonnxruntime.so",
                 "lib/libopenvino_intel_cpu_plugin.so", "tools/dv/bin/ffmpeg"):
        if not (root / name).is_file():
            raise ValueError("Incomplete Linux release: " + name)
    check_deps(root)
    target.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=target.parent) as tmp:
        output = Path(tmp) / NAME
        subprocess.run(["tar", "--sort=name", "--mtime=@0", "--owner=0", "--group=0", "--numeric-owner",
                        *["--exclude=./" + p for p in sorted(OMIT)],
                        "-C", root, "-I", "xz -T2 --x86 --lzma2=preset=6", "-cf", output, "."], check=True)
        verify(root, output)
        output.replace(target)
    print(f"{target.name}: {target.stat().st_size} bytes")
    for name in sorted(OMIT):
        if (root / name).is_file():
            print("Excluded console-incompatible provider", name, (root / name).stat().st_size)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("bundle", type=Path)
    parser.add_argument("--out", type=Path, default=Path(NAME))
    args = parser.parse_args()
    package(args.bundle, args.out)
