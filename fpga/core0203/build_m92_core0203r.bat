@echo off
rem R-Type Leo MD-FX docs/35: core 0x0203 - core 0x0201 (the same drawing, the same timing) that counts, for the status
rem line, the PSRAM words that were not settled at 150 ns (taken at 175: T, the tile rows') and the mapper's steals (G).
rem Three seeds; each core and its pin report beside this file. Run one bat at a time.
set Q=S:\KoboPort\sega-toolchain-12.1\sega\altera_lite\quartus\bin64
del /q %~dp0done_core0203r.txt 2>nul
for %%s in (1 2 3) do (
  cd /d %~dp0mega-ed-pub\fpga\fpga_pro
  if exist map_m92_core0203rs%%s rmdir /s /q map_m92_core0203rs%%s
  mkdir map_m92_core0203rs%%s
  copy /y base_core0200\mega-pro.qpf map_m92_core0203rs%%s\ > nul
  copy /y base_core0200\topcfg.sv map_m92_core0203rs%%s\ > nul
  copy /y base_core0200\m92.sdc map_m92_core0203rs%%s\ > nul
  copy /y base_core0200\mega-pro.qsf map_m92_core0203rs%%s\ > nul
  echo set_global_assignment -name VERILOG_MACRO "M92_GAME_BOARD=0">> map_m92_core0203rs%%s\mega-pro.qsf
  echo set_global_assignment -name VERILOG_MACRO "M92_VERSION=515">> map_m92_core0203rs%%s\mega-pro.qsf
  echo set_global_assignment -name SEED %%s>> map_m92_core0203rs%%s\mega-pro.qsf
  "%Q%\quartus_sh.exe" --flow compile map_m92_core0203rs%%s/mega-pro > %~dp0m92_core0203rs%%s_build.log 2>&1
  copy /y map_m92_core0203rs%%s\output_files\mega-pro.fit.summary %~dp0m92_core0203rs%%s.fit.summary.txt > nul
  copy /y map_m92_core0203rs%%s\output_files\mega-pro.sta.summary %~dp0m92_core0203rs%%s.sta.summary.txt > nul
  copy /y map_m92_core0203rs%%s\output_files\mega-pro.rbf %~dp0m92_core0203rs%%s_mega-pro.rbf > nul
  cd map_m92_core0203rs%%s
  "%Q%\quartus_sta.exe" -t ..\io.tcl %~dp0m92_core0203rs%%s.io.txt > %~dp0m92_core0203rs%%s_io.log 2>&1
)
echo done > %~dp0done_core0203r.txt
