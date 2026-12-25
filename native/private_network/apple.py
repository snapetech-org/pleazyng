"""Build a native dynamic library for the selected Apple SDK from a Go archive."""
import os
from pathlib import Path
import subprocess
import sys
import tempfile


def build(sdk: str, arch: str, minimum: str, output: Path):
    target = 'tvos' if sdk.startswith('appletv') else 'ios'
    triple = f'{arch}-apple-{target}{minimum}' + ('-simulator' if sdk.endswith('simulator') else '')
    sysroot = subprocess.check_output(['xcrun', '--sdk', sdk, '--show-sdk-path'], text=True).strip()
    flags = f'-target {triple} -isysroot "{sysroot}"'
    env = dict(os.environ, GOOS='ios', GOARCH='amd64' if arch == 'x86_64' else 'arm64',
               CGO_ENABLED='1', CC='clang', CGO_CFLAGS=flags, CGO_LDFLAGS=flags)
    with tempfile.TemporaryDirectory(dir=output.parent) as tmp:
        archive = Path(tmp) / 'network.a'
        subprocess.run(['go', 'build', '-mod=readonly','-tags=ts_omit_logtail', '-trimpath', '-buildmode=c-archive',
                        '-o', str(archive), '.'], cwd=Path(__file__).parent, env=env, check=True)
        subprocess.run(['xcrun', '--sdk', sdk, 'clang', '-target', triple, '-isysroot', sysroot,
                        '-dynamiclib', '-Wl,-force_load,' + str(archive), '-headerpad_max_install_names',
                        '-install_name', '@rpath/pleazyng_network.framework/pleazyng_network',
                        '-framework', 'CoreFoundation', '-framework', 'Foundation',
                        '-framework', 'Security', '-framework', 'SystemConfiguration',
                        '-lresolv', '-o', str(output)], check=True)


if __name__ == '__main__':
    build(sys.argv[1], sys.argv[2], sys.argv[3], Path(sys.argv[4]))
