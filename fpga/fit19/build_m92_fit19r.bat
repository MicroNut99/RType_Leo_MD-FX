@echo off
rem R-Type Leo MD-FX docs/30, fit 19r: the core for R-Type Leo - fit 10b's logic + the tile-row rule (m92_psram.sv: a CPU read
rem never ahead of a tile row), the game's board byte fixed, fit 10b's SRAM-side register places (sram_locs.qsf).
rem Five placement seeds; each core and its pin report beside this file. About 15 minutes. Run one bat at a time.
set Q=S:\KoboPort\sega-toolchain-12.1\sega\altera_lite\quartus\bin64
del /q %~dp0done_fit19r.txt 2>nul
for %%s in (1 2 3 4 5) do (
  cd /d %~dp0mega-ed-pub\fpga\fpga_pro
  if exist map_m92_fit19rs%%s rmdir /s /q map_m92_fit19rs%%s
  mkdir map_m92_fit19rs%%s
  copy /y base_fit19\mega-pro.qpf map_m92_fit19rs%%s\ > nul
  copy /y base_fit19\topcfg.sv map_m92_fit19rs%%s\ > nul
  copy /y base_fit19\m92.sdc map_m92_fit19rs%%s\ > nul
  copy /y base_fit19\mega-pro.qsf map_m92_fit19rs%%s\ > nul
  echo set_global_assignment -name VERILOG_MACRO "M92_GAME_BOARD=0">> map_m92_fit19rs%%s\mega-pro.qsf
  echo set_global_assignment -name VERILOG_MACRO "M92_VERSION=289">> map_m92_fit19rs%%s\mega-pro.qsf
  echo set_global_assignment -name SEED %%s>> map_m92_fit19rs%%s\mega-pro.qsf
  type %~dp0sram_locs.qsf >> map_m92_fit19rs%%s\mega-pro.qsf
  "%Q%\quartus_sh.exe" --flow compile map_m92_fit19rs%%s/mega-pro > %~dp0m92_fit19rs%%s_build.log 2>&1
  copy /y map_m92_fit19rs%%s\output_files\mega-pro.fit.summary %~dp0m92_fit19rs%%s.fit.summary.txt > nul
  copy /y map_m92_fit19rs%%s\output_files\mega-pro.rbf %~dp0m92_fit19rs%%s_mega-pro.rbf > nul
  cd map_m92_fit19rs%%s
  "%Q%\quartus_sta.exe" -t ..\io.tcl %~dp0m92_fit19rs%%s.io.txt > %~dp0m92_fit19rs%%s_io.log 2>&1
)
echo done > %~dp0done_fit19r.txt
