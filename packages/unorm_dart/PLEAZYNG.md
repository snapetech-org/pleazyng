# Pleazyng normalization table storage

This package is the exact published `unorm_dart` 0.3.2 archive, with one native storage change:
`lib/src/unormdata.dart` declares its generated lookup table with `const` instead
of `final`. A conditional import in `uchar.dart` keeps the exact original table
from `unormdata_web.dart` on web targets (`dart.library.js_interop`), avoiding the
larger JavaScript representation of const integer-keyed maps. The NFC, NFD, NFKC and NFKD algorithms, Unicode 17.0 data, public API,
cache and Hangul composition code are unchanged. The normalizers only read this
internal table. Constant data avoids generating a large mutable-map initializer
and permits shared immutable empty maps.

All upstream files, including the MIT license and tests, are retained. The
archive and every file are pinned by
`scripts/localization/unorm-vendor.lock.json`.
Run `python3 scripts/localization/verify_unorm_vendor.py` after changes or a
dependency update. An upstream version or data regeneration requires reviewing
the native declaration and conditional import changes and rerunning the differential qualification; do
not patch a shared pub cache. The app's direct dependency resolves to this vendored path, recorded in
`pubspec.lock`.

The package's upstream normalization test expects a separately downloaded UCD
fixture. The maintained Pleazyng qualification tool verifies the pinned Unicode
17.0.0 fixture and compares all four forms against the unchanged upstream
package, including every scalar value and ill-formed UTF-16 behavior. It keeps
those qualification-only calls out of the paired size probe.

Upstream: <https://pub.dev/packages/unorm_dart/versions/0.3.2> and
<https://github.com/yshrsmz/unorm-dart>. Copyright and license remain in `LICENSE`.
