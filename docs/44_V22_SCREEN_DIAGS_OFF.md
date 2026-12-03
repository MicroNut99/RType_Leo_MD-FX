# 44 - V22: SCREEN DIAGS off by default (2 Dec 2026)

The owner, 2 Dec 17:31: "Turn the timing/diags off by default."

- `M92_STATUS` 0 (the Makefile's default and main.c's): no status line unless SCREEN DIAGS is set ON or FULL in the menu.
- V18-V21 set FULL themselves on core 0x0207 on (the steal record, docs/39-40): gone - the record is still read, and shown
  on FULL's second line when asked for.
- A save holding a value past FULL now gives OFF (was ON).

Everything else is V21's. Kit `sd_v22_core0209` (V22 + core 0x0209 seed 1, `mega-pro.rbf` `7b555b36...`, the file
`20d24393...`); a new name, so a fresh save.
