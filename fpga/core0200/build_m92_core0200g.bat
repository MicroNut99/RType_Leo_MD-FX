@echo off
rem R-Type Leo MD-FX docs/34: core 0x0202 for Gun Force II - a new SRAM controller (fpga/rtl/m92_sram2.sv): a read 2 clocks,
rem a write 2 clocks with WE from a falling-edge flip-flop, low only while the address and data stand (12.5 ns either side),
rem writes never hold the CPU, GA21's copy read ahead. No register placements, no pin constraints: the margin does not
rem depend on the routing. Three seeds; each core and its pin report beside this file. Run one bat at a time.
set Q=S:\KoboPort\sega-toolchain-12.1\sega\altera_lite\quartus\bin64
del /q %~dp0done_core0200g.txt 2>nul
for %%s in (1 2 3) do (
  cd /d %~dp0mega-ed-pub\fpga\fpga_pro
  if exist map_m92_core0200gs%%s rmdir /s /q map_m92_core0200gs%%s
  mkdir map_m92_core0200gs%%s
  copy /y base_core0200\mega-pro.qpf map_m92_core0200gs%%s\ > nul
  copy /y base_core0200\topcfg.sv map_m92_core0200gs%%s\ > nul
  copy /y base_core0200\m92.sdc map_m92_core0200gs%%s\ > nul
  copy /y base_core0200\mega-pro.qsf map_m92_core0200gs%%s\ > nul
  echo set_global_assignment -name VERILOG_MACRO "M92_GAME_BOARD=6">> map_m92_core0200gs%%s\mega-pro.qsf
  echo set_global_assignment -name VERILOG_MACRO "M92_VERSION=514">> map_m92_core0200gs%%s\mega-pro.qsf
  echo set_global_assignment -name SEED %%s>> map_m92_core0200gs%%s\mega-pro.qsf
  "%Q%\quartus_sh.exe" --flow compile map_m92_core0200gs%%s/mega-pro > %~dp0m92_core0200gs%%s_build.log 2>&1
  copy /y map_m92_core0200gs%%s\output_files\mega-pro.fit.summary %~dp0m92_core0200gs%%s.fit.summary.txt > nul
  copy /y map_m92_core0200gs%%s\output_files\mega-pro.sta.summary %~dp0m92_core0200gs%%s.sta.summary.txt > nul
  copy /y map_m92_core0200gs%%s\output_files\mega-pro.rbf %~dp0m92_core0200gs%%s_mega-pro.rbf > nul
  cd map_m92_core0200gs%%s
  "%Q%\quartus_sta.exe" -t ..\io.tcl %~dp0m92_core0200gs%%s.io.txt > %~dp0m92_core0200gs%%s_io.log 2>&1
)
echo done > %~dp0done_core0200g.txt
