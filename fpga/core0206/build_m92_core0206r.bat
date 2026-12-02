@echo off
rem R-Type Leo MD-FX docs/38: core 0x0206 - core 0x0205 + all of bank 26 the window's (a lock, pad or poke read no longer
rem takes PSRAM chip 1 from the core: the tile rows late in lines 10-100). Three seeds; each core and its pin report here.
rem Run one bat at a time.
set Q=S:\KoboPort\sega-toolchain-12.1\sega\altera_lite\quartus\bin64
del /q %~dp0done_core0206r.txt 2>nul
for %%s in (1 2 3) do (
  cd /d %~dp0mega-ed-pub\fpga\fpga_pro
  if exist map_m92_core0206rs%%s rmdir /s /q map_m92_core0206rs%%s
  mkdir map_m92_core0206rs%%s
  copy /y base_core0200\mega-pro.qpf map_m92_core0206rs%%s\ > nul
  copy /y base_core0200\topcfg.sv map_m92_core0206rs%%s\ > nul
  copy /y base_core0200\m92.sdc map_m92_core0206rs%%s\ > nul
  copy /y base_core0200\mega-pro.qsf map_m92_core0206rs%%s\ > nul
  echo set_global_assignment -name VERILOG_MACRO "M92_GAME_BOARD=0">> map_m92_core0206rs%%s\mega-pro.qsf
  echo set_global_assignment -name VERILOG_MACRO "M92_VERSION=518">> map_m92_core0206rs%%s\mega-pro.qsf
  echo set_global_assignment -name SEED %%s>> map_m92_core0206rs%%s\mega-pro.qsf
  "%Q%\quartus_sh.exe" --flow compile map_m92_core0206rs%%s/mega-pro > %~dp0m92_core0206rs%%s_build.log 2>&1
  copy /y map_m92_core0206rs%%s\output_files\mega-pro.fit.summary %~dp0m92_core0206rs%%s.fit.summary.txt > nul
  copy /y map_m92_core0206rs%%s\output_files\mega-pro.sta.summary %~dp0m92_core0206rs%%s.sta.summary.txt > nul
  copy /y map_m92_core0206rs%%s\output_files\mega-pro.rbf %~dp0m92_core0206rs%%s_mega-pro.rbf > nul
  cd map_m92_core0206rs%%s
  "%Q%\quartus_sta.exe" -t ..\io.tcl %~dp0m92_core0206rs%%s.io.txt > %~dp0m92_core0206rs%%s_io.log 2>&1
)
echo done > %~dp0done_core0206r.txt
