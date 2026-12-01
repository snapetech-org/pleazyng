#!/usr/bin/env bash
# Build the experimental direct-play client using the installed Vega 2 SDK.
set -euo pipefail
if [[ $# != 1 || -e $1 || -L $1 ]]; then
  echo 'Usage: vega/build.sh NEW_OUTPUT_DIRECTORY' >&2
  exit 2
fi
output=$(realpath -m -- "$1")
src=$(cd -- "$(dirname -- "$0")" && pwd)
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
mkdir "$work/web" "$work/packages"
cp "$src"/{package.json,package-lock.json} "$work/web/"
cp -r "$src/web" "$work/web/"
(cd "$work/web" && npm ci && npm run bundle)
vega project generate --template vegaWebview --name PleazyngMotion \
  --packageId org.snapetech.pleazyng.motionpreview --outputDir "$work/project"
cp "$src/"{App.tsx,NativeAudio.tsx,gameInvite.ts} "$work/project/src/"
cp "$work/web/web/"{index.html,bundle.js} "$work/project/assets/"
cp "$work/web/node_modules/mediabunny/LICENSE" "$work/project/assets/Mediabunny-LICENSE.txt"
cp "$src/third-party.html" "$work/project/assets/"
python3 - "$src/../pubspec.yaml" "$work/project" <<'PY'
import json
import re
import sys
from pathlib import Path
version = re.search(r"^version: (\d+\.\d+\.\d+)\+(\d+)$", Path(sys.argv[1]).read_text(), re.M)
if not version:
    raise SystemExit("Missing application version")
project = Path(sys.argv[2])
manifest = project / 'manifest.toml'
text = manifest.read_text()
for key, replacement in [('title', '"Pleazyng Motion Preview"'), ('version', f'"{version[1]}"'), ('build-number', version[2])]:
    text, count = re.subn(rf'^{key} = [^\n]+$', f'{key} = {replacement}', text, flags=re.M)
    if count != 1:
        raise SystemExit(f"Unexpected Vega manifest field {key}")
services = [
    'com.amazon.mediametrics.service',
    'com.amazon.mediabuffer.service',
    'com.amazon.mediatransform.service',
    'com.amazon.audio.stream',
    'com.amazon.audio.control',
    'com.amazon.media.server',
    'com.amazon.media.playersession.service',
]
if not re.search(r'^\[wants\]$', text, re.M):
    text += '\n[wants]\n'
for service in services:
    if ('"' + service + '"') not in text:
        text += f'\n[[wants.service]]\nid = "{service}"\n'
manifest.write_text(text)
package = project / 'package.json'
config = json.loads(package.read_text())
config['dependencies']['@amazon-devices/react-native-w3cmedia'] = '~2.1.80'
config.setdefault('devDependencies', {})['@babel/plugin-transform-react-jsx'] = '^7.27.1'
package.write_text(json.dumps(config, indent=2) + '\n')
babel = project / 'babel.config.js'
with babel.open('a') as current:
    current.write("""
const templateConfig = module.exports;
function configureAudio(config) {
  const presets = (config.presets || []).map(preset => {
    const parts = Array.isArray(preset) ? preset : [preset];
    return parts[0] === 'module:metro-react-native-babel-preset'
      ? [parts[0], {...parts[1], useTransformReactJSXExperimental: true}]
      : preset;
  });
  return {...config, presets, plugins: [
    ...(config.plugins || []),
    ['@babel/plugin-transform-react-jsx', {runtime: 'automatic'}],
  ]};
}
module.exports = typeof templateConfig === 'function'
  ? api => configureAudio(templateConfig(api))
  : configureAudio(templateConfig);
""")
PY
(cd "$work/project" && npm install && npm run build:release)
for arch in aarch64 armv7 x86_64; do
  files=("$work/project/build/$arch-release/"*.vpkg)
  [[ ${#files[@]} == 1 && -s ${files[0]} ]]
  cp -- "${files[0]}" "$work/packages/pleazyng-motion-$arch.vpkg"
done
mkdir -p -- "$(dirname -- "$output")"
mkdir -- "$output"
cp "$work/packages/"*.vpkg "$output/"
(cd "$output" && sha256sum -- *.vpkg > SHA256SUMS)
