@echo off
rem R-Type Leo MD-FX docs/29, fit 18L: the per-game cores with the SRAM pins' registers placed where fit 10b has them.
rem 1. reads fit 10b's placement of every register on an SRAM pin (sram_locs.tcl on ..\fit10b) and fit 10b's own pin report;
rem 2. adds those places to fit 18's R-Type and Gun Force II projects (seed 1); 3. builds both, each with its pin report.
rem About 15 minutes. Run it alone.
set Q=S:\KoboPort\sega-toolchain-12.1\sega\altera_lite\quartus\bin64
set P10=%~dp0..\fit10b\mega-ed-pub\fpga\fpga_pro\map_m92_fit10b
cd /d %P10%
"%Q%\quartus_sta.exe" -t %~dp0sram_locs.tcl mega-pro %~dp0sram_locs.qsf > %~dp0sram_locs.log 2>&1
"%Q%\quartus_sta.exe" -t %~dp0..\fit18\mega-ed-pub\fpga\fpga_pro\io.tcl %~dp0m92_fit10b.io.txt > %~dp0m92_fit10b_io.log 2>&1
for %%g in (r g) do (
  cd /d %~dp0..\fit18\mega-ed-pub\fpga\fpga_pro
  if exist map_m92_fit18L%%g rmdir /s /q map_m92_fit18L%%g
  mkdir map_m92_fit18L%%g
  copy /y map_m92_fit18%%gs1\mega-pro.qpf map_m92_fit18L%%g\ > nul
  copy /y map_m92_fit18%%gs1\topcfg.sv map_m92_fit18L%%g\ > nul
  copy /y map_m92_fit18%%gs1\m92.sdc map_m92_fit18L%%g\ > nul
  copy /y map_m92_fit18%%gs1\mega-pro.qsf map_m92_fit18L%%g\ > nul
  type %~dp0sram_locs.qsf >> map_m92_fit18L%%g\mega-pro.qsf
  "%Q%\quartus_sh.exe" --flow compile map_m92_fit18L%%g/mega-pro > %~dp0m92_fit18L%%g_build.log 2>&1
  copy /y map_m92_fit18L%%g\output_files\mega-pro.fit.summary %~dp0m92_fit18L%%g.fit.summary.txt > nul
  copy /y map_m92_fit18L%%g\output_files\mega-pro.rbf %~dp0m92_fit18L%%g_mega-pro.rbf > nul
  cd map_m92_fit18L%%g
  "%Q%\quartus_sta.exe" -t ..\io.tcl %~dp0m92_fit18L%%g.io.txt > %~dp0m92_fit18L%%g_io.log 2>&1
)
echo done > %~dp0done_fit18L.txt
