#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

if [[ "${1:-}" == "--check" ]]; then
  shift
  exec python3 scripts/checks/check_codegen.py "$@"
fi

dart run scripts/codegen/generate_ducet_ranks.dart
dart run scripts/codegen/generate_hid_key_labels.dart
dart run scripts/codegen/generate_iso_639_data.dart
python3 scripts/codegen/generate_relay_protocol.py
python3 scripts/codegen/generate_product_capabilities.py
python3 scripts/codegen/generate_localized_quantities.py
python3 scripts/codegen/generate_platform_locales.py
python3 scripts/codegen/pack_locale_display_data.py
python3 scripts/codegen/pack_bundled_fonts.py
python3 scripts/codegen/generate_packed_shaders.py
python3 scripts/codegen/pack_autoeq.py
dart run slang
python3 scripts/localization/postprocess_apple_store_l10n.py
python3 scripts/localization/pack_plain_translations.py
python3 scripts/localization/verify_unorm_vendor.py
python3 scripts/localization/generate_widget_localizations.py
python3 scripts/codegen/generate_romm_translations.py
dart run build_runner build "$@"
