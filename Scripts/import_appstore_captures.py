"""Preserve named XCTest PNG attachments and record their origin without changing pixels."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import shutil
import struct

devices = {
    'iPhone-Large-1320x2868': (1320, 2868, '1.0.2', '4'),
    'iPad-13-2064x2752': (2064, 2752, '1.0.2', '4'),
    'Duo-Outer': (1398, 2034, '1.0.3', '5'),
    # XCTest stores the inside display with EXIF orientation 6 and rounds its odd edges.
    'Duo-Inner': (2006, 2852, '1.0.3', '5'),
}

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('attachments', type=Path)
parser.add_argument('--device', required=True, choices=devices)
parser.add_argument('--screens', nargs='+', help='Refresh only these named screens, e.g. 01-home 07-settings')
args = parser.parse_args()
all_screens = {f'{i:02}-{name}' for i, name in enumerate(['home', 'folders', 'editor', 'background', 'selection', 'export', 'settings', 'home-actions'], start=1)}
requested = set(args.screens) if args.screens else all_screens
assert requested and requested <= all_screens, 'Unknown screen name'

root = Path(__file__).resolve().parents[1]
expected_w, expected_h, version, build = devices[args.device]
out = root / 'Design/AppStore/Captures' / ('v' + version)
folder = out / 'ko-KR' / args.device
folder.mkdir(parents=True, exist_ok=True)
manifest = json.loads((args.attachments / 'manifest.json').read_text())
seen = set()
pending = []
for test in manifest:
    for attachment in test['attachments']:
        name = attachment['suggestedHumanReadableName']
        match = re.match(r'store-(\d{2}-[a-z-]+)', name)
        if not match or match[1] not in requested:
            continue
        assert not attachment['isAssociatedWithFailure'], 'Cannot publish failed-test captures'
        source = args.attachments / attachment['exportedFileName']
        data = source.read_bytes()
        assert data[:8] == b'\x89PNG\r\n\x1a\n', 'Expected original PNG'
        width, height = struct.unpack('>II', data[16:24])
        expected = expected_w, expected_h
        assert (width, height) == expected, (name, width, height)
        dest = folder / (match[1] + '.png')
        assert dest.name not in seen, 'Duplicate named capture'
        seen.add(dest.name)
        pending.append((source, dest, data))
required = {name + '.png' for name in requested}
assert required <= seen, 'Incomplete capture set: ' + str(required - seen)
for source, dest, data in pending:
    shutil.copy2(source, dest)
    assert dest.read_bytes() == data
entries = []
for p in sorted((out / 'ko-KR').rglob('*.png')):
    data = p.read_bytes()
    width, height = struct.unpack('>II', data[16:24])
    entries.append({'file': str(p.relative_to(out)), 'appVersion': version, 'build': build, 'width': width, 'height': height, 'sha256': hashlib.sha256(data).hexdigest()})
(out / 'manifest.json').write_text(json.dumps(entries, ensure_ascii=False, indent=2) + '\n')
cards = ''.join(f'<a href="{e["file"]}"><img src="{e["file"]}" loading="lazy"><span>{e["file"]}</span></a>' for e in entries)
(out / 'index.html').write_text('<!doctype html><html lang="ko"><meta charset="utf-8"><title>TCON captures</title><style>body{font-family:sans-serif;margin:32px;background:#eef1fc;color:#1b34a8}main{display:grid;grid-template-columns:repeat(4,minmax(0,1fr));gap:24px}a{display:block;font-size:12px;overflow-wrap:anywhere}img{width:100%;display:block}span{display:block;margin-top:8px}</style><h1>TCON Maker ' + version + ' (' + build + ')</h1><p>실제 앱 화면 원본</p><main>' + cards + '</main></html>')
print(f'Preserved {len(seen)} original captures for {args.device}')
