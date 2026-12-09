"""Lossless runtime artwork and stable encodings of unchanged brand pixels."""

from __future__ import annotations

import base64
import hashlib
import io
import re
import struct
from pathlib import Path

from PIL import Image


_EMBEDDED_PNG = re.compile(rb'data:image/png;base64,([A-Za-z0-9+/=]+)')


def same_pixels(left: bytes, right: bytes) -> bool:
    """Compare decoded pixels and color profiles, including transparent RGB."""
    try:
        with Image.open(io.BytesIO(left)) as a, Image.open(io.BytesIO(right)) as b:
            return (
                a.size == b.size
                and a.info.get('icc_profile') == b.info.get('icc_profile')
                and a.convert('RGBA').tobytes() == b.convert('RGBA').tobytes()
            )
    except (OSError, ValueError):
        return False


def same_icon_frames(left: bytes, right: bytes) -> bool:
    """Compare every PNG frame generated for ICO, including duplicate sizes.

    Opening an ICO normally decodes only its largest frame. Parse its directory
    instead, preserving frame order, dimensions, planes, depth and PNG format.
    Other ICO encodings are deliberately not treated as equivalent.
    """
    def frames(data):
        if data[:4] != b'\x00\x00\x01\x00':
            raise ValueError('Not an ICO')
        count = struct.unpack_from('<H', data, 4)[0]
        directory_end = 6 + count * 16
        if not count or directory_end > len(data):
            raise ValueError('Invalid ICO directory')
        result = []
        for index in range(count):
            entry = data[6 + index * 16:22 + index * 16]
            length, offset = struct.unpack_from('<II', entry, 8)
            if offset < directory_end or offset + length > len(data):
                raise ValueError('Invalid ICO frame bounds')
            frame = data[offset:offset + length]
            if frame[:16] != b'\x89PNG\r\n\x1a\n\x00\x00\x00\x0dIHDR':
                raise ValueError('ICO frame is not PNG')
            # Directory dimensions/depth and PNG IHDR dimensions/depth/type.
            result.append((entry[:8] + frame[16:26], frame))
        return result

    try:
        before, after = frames(left), frames(right)
        return len(before) == len(after) and all(
            a[0] == b[0] and same_pixels(a[1], b[1]) for a, b in zip(before, after)
        )
    except (ValueError, struct.error):
        return False


def retain_equivalent_encoding(path: Path, rendered: bytes) -> bytes:
    """Avoid unrelated PNG encoder churn when regenerating approved artwork.

    Pillow's PNG encoder also depends on the host zlib. Preserve a committed
    lossless encoding only when every decoded pixel and its color profile match
    the new render. SVG templates must also match outside their embedded PNG;
    ICOs must match every frame, including its dimensions and color depth.
    Changed artwork always uses the newly rendered bytes.
    """
    if not path.is_file() or path.suffix not in ('.png', '.svg', '.ico'):
        return rendered
    existing = path.read_bytes()
    if existing == rendered:
        return existing
    if path.suffix == '.png':
        return existing if same_pixels(existing, rendered) else rendered
    if path.suffix == '.ico':
        return existing if same_icon_frames(existing, rendered) else rendered
    before, after = _EMBEDDED_PNG.findall(existing), _EMBEDDED_PNG.findall(rendered)
    if len(before) != 1 or len(after) != 1:
        return rendered
    if _EMBEDDED_PNG.sub(b'PNG', existing) != _EMBEDDED_PNG.sub(b'PNG', rendered):
        return rendered
    try:
        equivalent = same_pixels(base64.b64decode(before[0], validate=True),
                                 base64.b64decode(after[0], validate=True))
    except ValueError:
        return rendered
    return existing if equivalent else rendered


def runtime_artwork_exports(root: Path, targets: list[dict]) -> dict[str, bytes]:
    """Encode approved PNG masters as pixel-identical lossless WebP assets."""
    exports: dict[str, bytes] = {}
    for target in targets:
        source = root / target['source']
        output = target['path']
        if Path(output).suffix != '.webp' or output in exports:
            raise ValueError(f'Invalid or duplicate runtime artwork output: {output}')
        data = source.read_bytes()
        if hashlib.sha256(data).hexdigest() != target['source_sha256']:
            raise ValueError(f'Runtime artwork source checksum changed: {source}')
        with Image.open(io.BytesIO(data)) as image:
            if image.format != 'PNG':
                raise ValueError(f'Runtime artwork source must be PNG: {source}')
            options = {'icc_profile': image.info['icc_profile']} if 'icc_profile' in image.info else {}
            buffer = io.BytesIO()
            image.convert('RGBA').save(buffer, format='WEBP', lossless=True,
                                       method=6, exact=True, **options)
        encoded = buffer.getvalue()
        if not same_pixels(data, encoded):
            raise ValueError(f'Lossless runtime artwork changed pixels: {output}')
        if len(encoded) >= len(data):
            raise ValueError(f'Runtime WebP does not reduce the source size: {output}')
        exports[output] = encoded
    return exports
