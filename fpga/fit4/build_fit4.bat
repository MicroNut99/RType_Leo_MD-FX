@echo off
rem R-Type Leo MD-FX fit 4 (docs/05): the cart's M92 core alone - does it fit the EP4CE15 and meet 40 MHz?
rem Double-click. Results: fpga\fit4\results\ ; done_fit4.txt says it finished.
set Q=S:\KoboPort\sega-toolchain-12.1\sega\altera_lite\quartus\bin64
set W=%~dp0
if not exist "%W%results" mkdir "%W%results"
cd /d "%W%"
"%Q%\quartus_sh.exe" --flow compile m92cart > "%W%results\build.log" 2>&1
echo exit %ERRORLEVEL% > "%W%done_fit4.txt"
copy /y output_files\m92cart.map.summary "%W%results\" > nul
copy /y output_files\m92cart.fit.summary "%W%results\" > nul
copy /y output_files\m92cart.sta.summary "%W%results\" > nul
copy /y output_files\m92cart.map.rpt "%W%results\" > nul
copy /y output_files\m92cart.fit.rpt "%W%results\" > nul
echo done >> "%W%done_fit4.txt"
