#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
python3 - "$tmp" <<'PY'
from pathlib import Path
import sys,zipfile
d=Path(sys.argv[1])
with zipfile.ZipFile(d/'reader.zip','w',zipfile.ZIP_DEFLATED) as z:
    for name in ('../key','p/10.jpg','p/1.jpg','p/2.png','__MACOSX/1.jpg'):
        z.writestr(name,b'x')
    z.writestr('META-INF/container.xml','<container><rootfile full-path="OPS/book.opf"/></container>')
    z.writestr('OPS/book.opf','<package><manifest><item id="a" href="one.xhtml"/><item id="b" href="two.xhtml"/></manifest><spine><itemref idref="b"/><itemref idref="a"/></spine></package>')
    z.writestr('OPS/one.xhtml','<p>First</p>')
    z.writestr('OPS/two.xhtml','<html><head><title>Hide</title></head><body><p>Hello &amp; welcome</p><script>no</script><p>Read more</p></body></html>',zipfile.ZIP_STORED)
(d/'bad.zip').write_bytes((d/'reader.zip').read_bytes().replace(b'Hello',b'Jello'))
PY
if pkg-config --exists libxml-2.0; then
    read -ra flags <<< "$(pkg-config --cflags --libs libxml-2.0)"
else
    flags=("-I$(python3 -c 'import lxml;print(lxml.get_include()[0])')" -l:libxml2.so.2)
fi
g++ -std=c++17 -Wall -Wextra -Werror ps5/tests/library.cpp "${flags[@]}" -lz -o "$tmp/check"
"$tmp/check" "$tmp/reader.zip" "$tmp/bad.zip"
