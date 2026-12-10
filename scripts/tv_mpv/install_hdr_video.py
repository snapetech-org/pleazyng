"""Integrate the internal filtered-frame HDR VO into the pinned TV MPV tree."""
from pathlib import Path
import shutil
import sys

def integrate(tree):
    source = Path(__file__).parent
    replacements = {
        'meson.build': [("'video/out/vo_null.c',", "'video/out/vo_null.c',\n    'video/out/hdr_video.c',")],
        'video/out/vo.c': [
            ('extern const struct vo_driver video_out_null;',
             'extern const struct vo_driver video_out_pleazyng_hdr;\nextern const struct vo_driver video_out_null;'),
            ('    &video_out_null,', '    &video_out_null,\n    &video_out_pleazyng_hdr,')],
    }
    staged = {}
    for path, items in replacements.items():
        target = tree / path
        text = target.read_text()
        for old, new in items:
            if text.count(old) != 1 or new in text:
                raise ValueError(f'unexpected pinned MPV HDR anchor in {path}: {old}')
            text = text.replace(old, new)
        staged[target] = text
    for name in ('hdr_video.c', 'hdr_video.h'):
        shutil.copyfile(source / name, tree / 'video/out' / name)
    for target, text in staged.items():
        target.write_text(text)

if __name__ == '__main__':
    integrate(Path(sys.argv[1]))
