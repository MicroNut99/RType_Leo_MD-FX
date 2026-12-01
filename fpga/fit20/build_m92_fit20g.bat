@echo off
rem R-Type Leo MD-FX docs/33, fit 20g: Gun Force II's core - fit 19g's logic (fit 10b + the tile-row rule, board 6) with
rem the registers of the memory side (m92_sram, m92_psram, krikzz's pi_io and sys_cfg) placed where fit 18Lg has them (the Gun Force II core that ran clean on the console, 30 Nov 14:25), so
rem the SRAM's and both PSRAM chips' pin timing follow fit 18Lg's. Four seeds; each core and its pin report beside this
rem file. About 15 minutes. Run it alone. (Run 1, every register placed: no fit, 1,090 LABs of 963.)
set Q=S:\KoboPort\sega-toolchain-12.1\sega\altera_lite\quartus\bin64
del /q %~dp0done_fit20g.txt 2>nul
cd /d %~dp0..\fit18\mega-ed-pub\fpga\fpga_pro\map_m92_fit18Lg
"%Q%\quartus_sta.exe" -t %~dp0regs_locs.tcl mega-pro %~dp0regs_18Lg.qsf > %~dp0regs_locs.log 2>&1
findstr /r /c:"m92_sram:" /c:"m92_psram:" /c:"pi_io:" /c:"sys_cfg:" %~dp0regs_18Lg.qsf > %~dp0regs_mem.qsf
for %%A in (%~dp0regs_mem.qsf) do if %%~zA==0 (echo regs_mem.qsf is empty - nothing built > %~dp0done_fit20g.txt & exit /b)
for %%s in (1 2 3 4) do (
  cd /d %~dp0..\fit19\mega-ed-pub\fpga\fpga_pro
  if exist map_m92_fit20gs%%s rmdir /s /q map_m92_fit20gs%%s
  mkdir map_m92_fit20gs%%s
  copy /y base_fit19\mega-pro.qpf map_m92_fit20gs%%s\ > nul
  copy /y base_fit19\topcfg.sv map_m92_fit20gs%%s\ > nul
  copy /y base_fit19\m92.sdc map_m92_fit20gs%%s\ > nul
  copy /y base_fit19\mega-pro.qsf map_m92_fit20gs%%s\ > nul
  echo set_global_assignment -name VERILOG_MACRO "M92_GAME_BOARD=6">> map_m92_fit20gs%%s\mega-pro.qsf
  echo set_global_assignment -name VERILOG_MACRO "M92_VERSION=306">> map_m92_fit20gs%%s\mega-pro.qsf
  echo set_global_assignment -name SEED %%s>> map_m92_fit20gs%%s\mega-pro.qsf
  type %~dp0regs_mem.qsf >> map_m92_fit20gs%%s\mega-pro.qsf
  "%Q%\quartus_sh.exe" --flow compile map_m92_fit20gs%%s/mega-pro > %~dp0m92_fit20gs%%s_build.log 2>&1
  copy /y map_m92_fit20gs%%s\output_files\mega-pro.fit.summary %~dp0m92_fit20gs%%s.fit.summary.txt > nul
  copy /y map_m92_fit20gs%%s\output_files\mega-pro.rbf %~dp0m92_fit20gs%%s_mega-pro.rbf > nul
  cd map_m92_fit20gs%%s
  "%Q%\quartus_sta.exe" -t ..\io.tcl %~dp0m92_fit20gs%%s.io.txt > %~dp0m92_fit20gs%%s_io.log 2>&1
)
echo done > %~dp0done_fit20g.txt
