@echo off
rem R-Type Leo MD-FX docs/42: core 0x0209 - core 0x0208 + the effects buffer in the window (512 words of PSRAM chip 0
rem fetched by the core; the 32X reads the effects there, never through the mapper). Three seeds; each core and its pin report here.
rem Run one bat at a time.
set Q=S:\KoboPort\sega-toolchain-12.1\sega\altera_lite\quartus\bin64
del /q %~dp0done_core0209r.txt 2>nul
for %%s in (1 2 3) do (
  cd /d %~dp0mega-ed-pub\fpga\fpga_pro
  if exist map_m92_core0209rs%%s rmdir /s /q map_m92_core0209rs%%s
  mkdir map_m92_core0209rs%%s
  copy /y base_core0200\mega-pro.qpf map_m92_core0209rs%%s\ > nul
  copy /y base_core0200\topcfg.sv map_m92_core0209rs%%s\ > nul
  copy /y base_core0200\m92.sdc map_m92_core0209rs%%s\ > nul
  copy /y base_core0200\mega-pro.qsf map_m92_core0209rs%%s\ > nul
  echo set_global_assignment -name VERILOG_MACRO "M92_GAME_BOARD=0">> map_m92_core0209rs%%s\mega-pro.qsf
  echo set_global_assignment -name VERILOG_MACRO "M92_VERSION=521">> map_m92_core0209rs%%s\mega-pro.qsf
  echo set_global_assignment -name SEED %%s>> map_m92_core0209rs%%s\mega-pro.qsf
  "%Q%\quartus_sh.exe" --flow compile map_m92_core0209rs%%s/mega-pro > %~dp0m92_core0209rs%%s_build.log 2>&1
  copy /y map_m92_core0209rs%%s\output_files\mega-pro.fit.summary %~dp0m92_core0209rs%%s.fit.summary.txt > nul
  copy /y map_m92_core0209rs%%s\output_files\mega-pro.sta.summary %~dp0m92_core0209rs%%s.sta.summary.txt > nul
  copy /y map_m92_core0209rs%%s\output_files\mega-pro.rbf %~dp0m92_core0209rs%%s_mega-pro.rbf > nul
  cd map_m92_core0209rs%%s
  "%Q%\quartus_sta.exe" -t ..\io.tcl %~dp0m92_core0209rs%%s.io.txt > %~dp0m92_core0209rs%%s_io.log 2>&1
)
echo done > %~dp0done_core0209r.txt
