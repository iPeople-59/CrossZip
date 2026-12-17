#!/usr/bin/env python3
"""Remove only OS-generated AppleDouble metadata from build input directories."""
from pathlib import Path
root=Path(__file__).resolve().parents[1]
for folder in ['Sources','.build-local/deps/include']:
    for p in (root/folder).rglob('._*'):
        if p.is_file():
            with p.open('rb') as f:magic=f.read(4)
            if magic==b'\x00\x05\x16\x07':p.unlink()
