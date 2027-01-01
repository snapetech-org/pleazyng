#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
if command -v dart >/dev/null; then
    # The native build can have Dart without a Flutter package installation.
    python3 - "$tmp/package_config.json" <<'PYCONFIG'
import json
from pathlib import Path
import sys

package = {"name": "plezy", "rootUri": Path.cwd().as_uri() + "/", "packageUri": "lib/"}
Path(sys.argv[1]).write_text(json.dumps({"configVersion": 2, "packages": [package]}))
PYCONFIG
    dart --packages="$tmp/package_config.json" --enable-asserts ps5/tests/apple_remote.dart
fi
# Test the real converter command serializer on push. Local runs can supply
# the same pinned patch (or a prepared kernel tree) without network access.
hdmi_source=${PS5_LINUX_PATCH:-}
if [[ -z "$hdmi_source" && ${GITHUB_ACTIONS:-} == true && ${GITHUB_EVENT_NAME:-} == push ]]; then
    revision=309a293991c1c619513d827a2cb5ac4dd685c2c0
    curl --fail --silent --show-error --location --retry 3 --max-time 60 \
        "https://raw.githubusercontent.com/ps5-linux/ps5-linux-patches/$revision/linux.patch" \
        -o "$tmp/linux.patch"
    hdmi_source="$tmp/linux.patch"
fi
if [[ -n "$hdmi_source" ]]; then
    # emulate.py verifies the SHA-256 of the patch before extracting code.
    python3 -B ps5/hdmi/emulate.py "$hdmi_source"
    # Reuse the pinned source for the host decoder tests later in this job.
    # The next step rechecks its digest and compiles its own test object.
    if [[ "$hdmi_source" == "$tmp/linux.patch" && -n ${RUNNER_TEMP:-} ]]; then
        cp "$hdmi_source" "$RUNNER_TEMP/ps5-display-reference.patch"
    fi
fi
cc -std=c11 -Wall -Wextra -Werror -pedantic -O2 -pthread ps5/tests/tempo.c -lm -o "$tmp/tempo"
"$tmp/tempo"
g++ -std=c++17 -Wall -Wextra -Werror -pedantic ps5/tests/playback_tools.cpp -o "$tmp/playback-tools"
"$tmp/playback-tools"
g++ -std=c++17 -Wall -Wextra -Werror -pedantic ps5/tests/sony_hdmi.cpp -o "$tmp/sony-hdmi"
"$tmp/sony-hdmi"
g++ -std=c++17 -Wall -Wextra -Werror -pedantic -pthread ps5/tests/dv_sony_owner.cpp -o "$tmp/dv-sony-owner"
"$tmp/dv-sony-owner"
g++ -std=c++17 -Wall -Wextra -Werror -pedantic -pthread ps5/tests/icc.cpp -o "$tmp/icc"
"$tmp/icc"
g++ -std=c++17 -Wall -Wextra -Werror -pedantic -pthread ps5/tests/dv_owner.cpp -o "$tmp/owner"
"$tmp/owner"
g++ -std=c++17 -Wall -Wextra -Werror -pedantic -pthread ps5/tests/dv_sony_driver.cpp -o "$tmp/dv-sony-driver"
"$tmp/dv-sony-driver"
cc -std=c11 -Wall -Wextra -Werror -pedantic ps5/tests/playback_stats.c -o "$tmp/playback-stats"
"$tmp/playback-stats"
cc -std=c11 -Wall -Wextra -Werror -pedantic ps5/tests/fel_presentation.c -o "$tmp/fel-presentation"
"$tmp/fel-presentation"
g++ -std=c++17 -Wall -Wextra -Werror -pedantic ps5/tests/home.cpp -o "$tmp/home"
"$tmp/home"
g++ -std=c++17 -Wall -Wextra -Werror -pedantic ps5/tests/find_next_state.cpp -o "$tmp/find-next-state"
"$tmp/find-next-state"
g++ -std=c++17 -Wall -Wextra -Werror -pedantic ps5/tests/video_textures.cpp -o "$tmp/video-textures"
"$tmp/video-textures"
cc -std=c11 -Wall -Wextra -Werror -pedantic ps5/tests/anvil_fast_policy.c -o "$tmp/anvil-fast-policy"
"$tmp/anvil-fast-policy"
g++ -std=c++17 -Wall -Wextra -Werror -pedantic ps5/tests/parental_controls.cpp -lcrypto -o "$tmp/parental-controls"
"$tmp/parental-controls"
python3 -B -c 'from pathlib import Path; import sys, ps5.tv; ps5.tv.generate(Path(sys.argv[1]))' "$tmp/tv_tokens.hpp"
g++ -std=c++17 -Wall -Wextra -Werror -pedantic -I"$tmp" ps5/tests/card_focus.cpp -o "$tmp/card-focus"
"$tmp/card-focus"
python3 -B scripts/test_ps5_hdmi_capture.py
python3 -B scripts/test_hdmi_capture.py
python3 -B -m unittest discover -s ps5/tests -v
bash -n ps5/build.sh
bash -n ps5/tests/dv_pinned.sh
bash -n ps5/tests/dv_movies.sh
bash ps5/tests/reader.sh
