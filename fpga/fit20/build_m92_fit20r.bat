@echo off
rem R-Type Leo MD-FX docs/32, fit 20r: core 0x0201 for R-Type Leo - the SRAM with margin on every pin (fpga/rtl/m92_sram2.sv:
rem a read 2 clocks, a write 3 clocks with WE inside a standing address, the CPU and GA21 held until their word is there).
rem No register placements, no pin constraints: the timing has room whatever the routing. Three seeds; each core and its
rem pin report beside this file. About 10 minutes. Run one bat at a time.
set Q=S:\KoboPort\sega-toolchain-12.1\sega\altera_lite\quartus\bin64
del /q %~dp0done_fit20r.txt 2>nul
for %%s in (1 2 3) do (
  cd /d %~dp0mega-ed-pub\fpga\fpga_pro
  if exist map_m92_fit20rs%%s rmdir /s /q map_m92_fit20rs%%s
  mkdir map_m92_fit20rs%%s
  copy /y base_fit20\mega-pro.qpf map_m92_fit20rs%%s\ > nul
  copy /y base_fit20\topcfg.sv map_m92_fit20rs%%s\ > nul
  copy /y base_fit20\m92.sdc map_m92_fit20rs%%s\ > nul
  copy /y base_fit20\mega-pro.qsf map_m92_fit20rs%%s\ > nul
  echo set_global_assignment -name VERILOG_MACRO "M92_GAME_BOARD=0">> map_m92_fit20rs%%s\mega-pro.qsf
  echo set_global_assignment -name VERILOG_MACRO "M92_VERSION=513">> map_m92_fit20rs%%s\mega-pro.qsf
  echo set_global_assignment -name SEED %%s>> map_m92_fit20rs%%s\mega-pro.qsf
  "%Q%\quartus_sh.exe" --flow compile map_m92_fit20rs%%s/mega-pro > %~dp0m92_fit20rs%%s_build.log 2>&1
  copy /y map_m92_fit20rs%%s\output_files\mega-pro.fit.summary %~dp0m92_fit20rs%%s.fit.summary.txt > nul
  copy /y map_m92_fit20rs%%s\output_files\mega-pro.sta.summary %~dp0m92_fit20rs%%s.sta.summary.txt > nul
  copy /y map_m92_fit20rs%%s\output_files\mega-pro.rbf %~dp0m92_fit20rs%%s_mega-pro.rbf > nul
  cd map_m92_fit20rs%%s
  "%Q%\quartus_sta.exe" -t ..\io.tcl %~dp0m92_fit20rs%%s.io.txt > %~dp0m92_fit20rs%%s_io.log 2>&1
)
echo done > %~dp0done_fit20r.txt
