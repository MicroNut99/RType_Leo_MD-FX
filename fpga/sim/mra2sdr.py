#!/usr/bin/env python3
"""mra2sdr.py <game.mra> <romdir> <out.sdr>
Builds what MiSTer's M92 core holds after loading an .mra (rtl/rom.sv's rom_loader): the ROM stream the .mra
describes, then each region placed at its rtl/m92_pkg.sv base (the sprite region reordered in 64-bit units unless
the board is 'wide sprites'). Writes <out.sdr> (the SDRAM image, byte addressed) and <out.sdr>.cfg (the board byte).
ROM files are found by CRC in any .zip in <romdir> (the owner's sets name them differently from the .mra)."""
import sys, re, zipfile, zlib, glob, xml.etree.ElementTree as ET
mra, romdir, outp = sys.argv[1:4]
bycrc = {}
for z in glob.glob(romdir + '/*.zip'):
    zf = zipfile.ZipFile(z)
    for i in zf.infolist():
        bycrc[i.CRC] = (zf, i.filename)
def part_bytes(p):
    crc = p.get('crc')
    if crc and int(crc, 16) in bycrc:
        zf, n = bycrc[int(crc, 16)]; return zf.read(n)
    if p.get('name'):
        raise SystemExit(f"missing ROM {p.get('name')} crc {crc}")
    return bytes(int(h, 16) for h in (p.text or '').split())
root = ET.parse(mra).getroot()
rom = [r for r in root.findall('rom') if r.get('index') == '0'][0]
stream = bytearray()
for el in rom:
    if el.tag == 'part':
        stream += part_bytes(el)
    elif el.tag == 'interleave':
        width = int(el.get('output')) // 8
        parts = [(part_bytes(p), p.get('map')) for p in el.findall('part')]
        n = len(parts[0][0]) * width // sum(1 for c in parts[0][1] if c != '0')
        out = bytearray(n)
        for data, m in parts:
            lanes = [(width - 1 - i, int(c)) for i, c in enumerate(m) if c != '0']   # rightmost = byte 0
            per = len(lanes)
            for k in range(len(data) // per):
                for ob, ib in lanes:
                    out[k * width + ob] = data[k * per + ib - 1]
        stream += out
# the loader (rtl/rom.sv)
BASES = {0: (0x0000000, 0, 0), 1: (0x0c00000, 0, 0), 2: (0x0400000, 1, 0), 3: (0, 0, 2), 4: (0, 0, 1), 5: (0x0300000, 0, 0), 6: (0x0400000, 0, 0)}
board = stream[0]; pos = 1; region = 0
sdr = bytearray(0x1000000)
while pos + 4 <= len(stream):
    idx = stream[pos]; region = region + 1 if idx == 0xff else idx & 15
    size = (stream[pos + 1] << 16) | (stream[pos + 2] << 8) | stream[pos + 3]; pos += 4
    base, reorder, bram = BASES[region]
    data = stream[pos:pos + size]; pos += size
    print(f"region {region}: {size:#x} bytes at {base:#x}{' (reordered)' if reorder else ''}{' (block RAM, not in the image)' if bram else ''}")
    if bram: continue
    for off in range(0, size) if reorder else []:
        o = (off & ~0x7f) | (((off >> 2) & 15) << 3) | (((off >> 6) & 1) << 2) | (off & 3)
        sdr[base + o] = data[off]
    if not reorder: sdr[base:base + size] = data
open(outp, 'wb').write(sdr)
open(outp + '.cfg', 'w').write(f"{board}\n")
print(f"board byte {board:#04x}; {outp}")
