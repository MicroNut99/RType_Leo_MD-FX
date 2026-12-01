@echo off
rem R-Type Leo MD-FX docs/34, fit 21g: Gun Force II's core - fit 19g's logic (fit 10b + the tile-row rule, board 6) with the
rem SRAM's reads taken at the falling edge (M92_RD_NEG, m92_sram.sv): 37.5 ns for a read instead of 25, so the read no
rem longer depends on the build's routing. The SRAM's pins and its writes unchanged. Version 0x0142. Four seeds; each core,
rem its pin report and its timing summary beside this file. About 15 minutes. Run it alone.
set Q=S:\KoboPort\sega-toolchain-12.1\sega\altera_lite\quartus\bin64
set F=%~dp0..\fit19\mega-ed-pub
del /q %~dp0done_fit21g.txt 2>nul
if not exist %~dp0mega-ed-pub\fpga\fpga_pro\base_fit19 (
  xcopy /e /i /q /y %F%\fpga\mapper %~dp0mega-ed-pub\fpga\mapper > nul
  mkdir %~dp0mega-ed-pub\fpga\fpga_pro\base_fit19
  for %%f in (clocks.sdc hwc.sv io.tcl top.sv) do copy /y %F%\fpga\fpga_pro\%%f %~dp0mega-ed-pub\fpga\fpga_pro\ > nul
  xcopy /i /q /y %F%\fpga\fpga_pro\base_fit19 %~dp0mega-ed-pub\fpga\fpga_pro\base_fit19 > nul
  copy /y %F%\LICENSE-mega-ed-pub-MIT.txt %~dp0mega-ed-pub\ > nul 2>nul
)
copy /y %~dp0m92_sram.sv %~dp0mega-ed-pub\fpga\mapper\lib_m92\m92_sram.sv > nul
for %%s in (1 2 3 4) do (
  cd /d %~dp0mega-ed-pub\fpga\fpga_pro
  if exist map_m92_fit21gs%%s rmdir /s /q map_m92_fit21gs%%s
  mkdir map_m92_fit21gs%%s
  copy /y base_fit19\mega-pro.qpf map_m92_fit21gs%%s\ > nul
  copy /y base_fit19\topcfg.sv map_m92_fit21gs%%s\ > nul
  copy /y base_fit19\m92.sdc map_m92_fit21gs%%s\ > nul
  copy /y base_fit19\mega-pro.qsf map_m92_fit21gs%%s\ > nul
  echo set_global_assignment -name VERILOG_MACRO "M92_GAME_BOARD=6">> map_m92_fit21gs%%s\mega-pro.qsf
  echo set_global_assignment -name VERILOG_MACRO "M92_VERSION=322">> map_m92_fit21gs%%s\mega-pro.qsf
  echo set_global_assignment -name VERILOG_MACRO "M92_RD_NEG=1">> map_m92_fit21gs%%s\mega-pro.qsf
  echo set_global_assignment -name SEED %%s>> map_m92_fit21gs%%s\mega-pro.qsf
  "%Q%\quartus_sh.exe" --flow compile map_m92_fit21gs%%s/mega-pro > %~dp0m92_fit21gs%%s_build.log 2>&1
  copy /y map_m92_fit21gs%%s\output_files\mega-pro.fit.summary %~dp0m92_fit21gs%%s.fit.summary.txt > nul
  copy /y map_m92_fit21gs%%s\output_files\mega-pro.sta.summary %~dp0m92_fit21gs%%s.sta.summary.txt > nul
  copy /y map_m92_fit21gs%%s\output_files\mega-pro.rbf %~dp0m92_fit21gs%%s_mega-pro.rbf > nul
  cd map_m92_fit21gs%%s
  "%Q%\quartus_sta.exe" -t ..\io.tcl %~dp0m92_fit21gs%%s.io.txt > %~dp0m92_fit21gs%%s_io.log 2>&1
)
echo done > %~dp0done_fit21g.txt
