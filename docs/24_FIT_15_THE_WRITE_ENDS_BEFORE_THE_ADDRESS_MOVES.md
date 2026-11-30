# 24 - fit 15: fit 13 on the console; fit 14's pins; the write ends before the address moves (29 Nov 2026)

## The videos of 17:27 / 17:29 (the console; fit 13's kit `sd_v13_fit13`, the only kit with a newer core - fit 14 had none)

- R-Type Leo (606 frames): `WORK RAM BYTE CHECK NG / WORK RAM WORD CHECK NG` from 10 s to the end: fit 13 fails as fit 12 did.
- Gun Force II (1,663 frames): boots, the title, the attract play. The title's still frames (29.5-34 s, 119 frames without the
  INSERT COIN blink, each against the median, in game pixels): **68 frames with runs of 3-10 wrong pixels, 111 runs, lines
  9-54, x 64-135** - the same as fit 10b's `frame_00887.zip` (22 of 40 frames, lines 10-56, x 64-136). Fit 13 does not
  have docs/23's fix: expected.

## Fit 14's pins (built 17:12; `m92_fit14.io.txt`, the slow model)

A read: 8.80 + 10 + 4.95 = 23.75 ns (the best yet). Its write is fit 10b's (the enables low the whole clock), but the
write enable rises 11.48-12.12 ns after the edge while the next access's address starts changing at 6.61 ns: the write
can run into the next word for up to 5.5 ns (fit 10b: 1.0 ns; the same comparison in the fast model 3.8 / 1.6). Not
shipped.

## Why fits 11-13 failed the RAM test, as far as it can be told

| | A read (25 ns) | The write | RAM test |
|---|---|---|---|
| fit 10b | 28.1 | the whole clock, WE up 1.0 ns after the address moves | passes (always) |
| fit 11 | 32.3 | the whole clock, 0.5 ns | failed once, passed once |
| fit 12 | 25.9 | gated, 8.65 ns, inside the address | fails every time |
| fit 13 | 24.1 | gated, 11.65 ns, inside the address | fails every time |

The gated writes are dead: on paper long enough for a 10 ns SRAM, on the console never written (the chip's real figures
are not known here). A two-clock write (fit 15's first draft: a hold clock after each write) makes the CPU's reads wait
up to 4 clocks where it takes its data after 2: the bench's R-Type Leo went another way from frame 277 - not kept.

## Fit 15 (version 0x0108)

Fit 14 (docs/23's tile-row fix, fit 10b otherwise) with the pins constrained to fit 10b's kind of write, done properly:
WE / CE / LB / UB out within 9.0 ns; the address and the data not before 9.5 ns and not after 11.5 ns (a read 11.5 + 10 +
setup). The constraints see the pins 3.74 ns later than the datasheet report (fits 13 and 14: slack against the report),
so 3.74 is added. Kit: `...\RType_Leo_MD-FX\fpga\fit15\build_m92_fit15.bat`; the io.txt is read before any kit.
