@echo off
rem R-Type Leo MD-FX docs/37: core 0x0205 - core 0x0204 + GA23's tile rows asked for two tiles ahead (96 clocks, not 48:
rem the dashes). Three seeds; each core and its pin report beside this file.
rem Run one bat at a time.
set Q=S:\KoboPort\sega-toolchain-12.1\sega\altera_lite\quartus\bin64
del /q %~dp0done_core0205r.txt 2>nul
for %%s in (1 2 3) do (
  cd /d %~dp0mega-ed-pub\fpga\fpga_pro
  if exist map_m92_core0205rs%%s rmdir /s /q map_m92_core0205rs%%s
  mkdir map_m92_core0205rs%%s
  copy /y base_core0200\mega-pro.qpf map_m92_core0205rs%%s\ > nul
  copy /y base_core0200\topcfg.sv map_m92_core0205rs%%s\ > nul
  copy /y base_core0200\m92.sdc map_m92_core0205rs%%s\ > nul
  copy /y base_core0200\mega-pro.qsf map_m92_core0205rs%%s\ > nul
  echo set_global_assignment -name VERILOG_MACRO "M92_GAME_BOARD=0">> map_m92_core0205rs%%s\mega-pro.qsf
  echo set_global_assignment -name VERILOG_MACRO "M92_VERSION=517">> map_m92_core0205rs%%s\mega-pro.qsf
  echo set_global_assignment -name SEED %%s>> map_m92_core0205rs%%s\mega-pro.qsf
  "%Q%\quartus_sh.exe" --flow compile map_m92_core0205rs%%s/mega-pro > %~dp0m92_core0205rs%%s_build.log 2>&1
  copy /y map_m92_core0205rs%%s\output_files\mega-pro.fit.summary %~dp0m92_core0205rs%%s.fit.summary.txt > nul
  copy /y map_m92_core0205rs%%s\output_files\mega-pro.sta.summary %~dp0m92_core0205rs%%s.sta.summary.txt > nul
  copy /y map_m92_core0205rs%%s\output_files\mega-pro.rbf %~dp0m92_core0205rs%%s_mega-pro.rbf > nul
  cd map_m92_core0205rs%%s
  "%Q%\quartus_sta.exe" -t ..\io.tcl %~dp0m92_core0205rs%%s.io.txt > %~dp0m92_core0205rs%%s_io.log 2>&1
)
echo done > %~dp0done_core0205r.txt
