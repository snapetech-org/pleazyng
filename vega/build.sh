#!/usr/bin/env bash
# Build the preview or Appstore test candidate using the installed Vega 2 SDK.
set -euo pipefail
profile=preview
if [[ ${1:-} == --appstore-candidate ]]; then
  profile=appstore
  shift
fi
if [[ $# != 1 || -e $1 || -L $1 ]]; then
  echo 'Usage: vega/build.sh [--appstore-candidate] NEW_OUTPUT_DIRECTORY' >&2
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
project_name=PleazyngMotion
package_id=org.snapetech.pleazyng.motionpreview
package_prefix=pleazyng-motion
store_support="$src/StoreSupport.tsx"
if [[ $profile == appstore ]]; then
  project_name=Pleazyng
  package_id=org.snapetech.pleazyng
  package_prefix=pleazyng-amazon-vega
  store_support="$src/store/StoreSupport.tsx"
fi
vega project generate --template vegaWebview --name "$project_name" \
  --packageId "$package_id" --outputDir "$work/project"
cp "$src/"{App.tsx,NativeAudio.tsx,gameInvite.ts} "$work/project/src/"
vega project generate --template basic-turbo-module --name PleazyngPrivateNetwork \
  --packageId org.snapetech.pleazyng.privatenetwork --outputDir "$work/native"
node "$src/scripts/ensure_turbo_module_cmake_policy.mjs" "$work/native/CMakeLists.txt"
mkdir -p "$work/native/src/turbo-modules" "$work/native/kepler/turbo-modules"
cp "$src/native/PleazyngPrivateNetwork.ts" "$work/native/src/turbo-modules/"
cp "$src/native/"{PleazyngPrivateNetwork.h,PleazyngPrivateNetwork.cpp} "$work/native/kepler/turbo-modules/"
cp "$src/native/AutoLinkInit.cpp" "$work/native/kepler/"
sed "s|@PLEAZYNG_PRIVATE_NETWORK_ROOT@|$src/..|g" "$src/native/private_network.cmake" \
  > "$work/native/pleazyng-private-network.cmake"
python3 - "$work/native/CMakeLists.txt" <<'PY'
import re
import sys
from pathlib import Path
path = Path(sys.argv[1])
text = path.read_text()
if text.count('set(SOURCES') != 1 or text.count('set(HEADERS') != 1:
    raise SystemExit('Unexpected Vega TurboModule source lists')
text, sources = re.subn(r'(set\(SOURCES\n)', r'\1    kepler/turbo-modules/PleazyngPrivateNetwork.cpp\n', text, count=1)
text, headers = re.subn(r'(set\(HEADERS\n)', r'\1    kepler/turbo-modules/PleazyngPrivateNetwork.h\n', text, count=1)
marker = 'kepler_add_turbo_module_library(PleazyngPrivateNetwork SHARED ${HEADERS} ${SOURCES})'
if sources != 1 or headers != 1 or text.count(marker) != 1:
    raise SystemExit('Unexpected Vega TurboModule CMake target')
idl = '''kepler_add_idl_import_library(
  pleazyng_private_profile_idl
  PACKAGES
  com.amazon.kepler.keystore
  com.amazon.kepler.security
  com.amazon.kepler.crypto
)
'''
text = text.replace(marker, idl + marker + '\ninclude(pleazyng-private-network.cmake)\ntarget_link_libraries(PleazyngPrivateNetwork PRIVATE pleazyng_private_profile_idl)')
path.write_text(text)
PY
cp "$store_support" "$work/project/src/StoreSupport.tsx"
cp "$work/web/web/"{index.html,bundle.js} "$work/project/assets/"
cp "$work/web/node_modules/mediabunny/LICENSE" "$work/project/assets/Mediabunny-LICENSE.txt"
cp "$src/third-party.html" "$work/project/assets/"
python3 - "$src/../pubspec.yaml" "$work/project" "$profile" <<'PY'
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
appstore = sys.argv[3] == 'appstore'
title = 'Pleazyng' if appstore else 'Pleazyng Motion Preview'
if 'com.amazon.category.main' not in text:
    raise SystemExit('Vega launcher category missing from generated manifest')
for key, replacement in [('title', json.dumps(title)), ('version', f'"{version[1]}"'), ('build-number', version[2])]:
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
config['dependencies']['@amazon-devices/react-native-w3cmedia'] = '2.3.5'
config['dependencies']['@amazon-devices/react-native-async-storage__async-storage'] = '~2.1.9000000001+1.23.1'
config['dependencies']['@amazon-devices/pleazyngprivatenetwork'] = 'file:modules/pleazyngprivatenetwork'
if appstore:
    config['dependencies']['@amazon-devices/keplerscript-appstore-iap-lib'] = '2.13.0'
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
(cd "$work/native" && npm install && npm run kepler-codegen && npm run build)
mkdir -p "$work/project/modules/pleazyngprivatenetwork"
cp -r "$work/native/dist" "$work/native/kepler" "$work/project/modules/pleazyngprivatenetwork/"
cp "$work/native/"{package.json,react-native.config.js} "$work/project/modules/pleazyngprivatenetwork/"
(cd "$work/project" && npm install && npm run build:release)
for arch in aarch64 armv7 x86_64; do
  files=("$work/project/build/$arch-release/"*.vpkg)
  [[ ${#files[@]} == 1 && -s ${files[0]} ]]
  cp -- "${files[0]}" "$work/packages/$package_prefix-$arch.vpkg"
done
# Measure the actual SDK packages before creating a distributable directory.
# Some SDK versions use opaque VPKG containers; those retain an archive-byte
# ceiling without pretending their installed size has been inspected.
python3 "$src/../scripts/packaging/release_sizes.py" "$work/packages/"*.vpkg \
  --output "$work/packages/package-size.json" --enforce
mkdir -p -- "$(dirname -- "$output")"
mkdir -- "$output"
cp "$work/packages/"*.vpkg "$work/packages/package-size.json" "$output/"
(cd "$output" && sha256sum -- *.vpkg > SHA256SUMS)
