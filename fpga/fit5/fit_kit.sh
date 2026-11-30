#!/bin/bash
# fit_kit.sh <M92 core checkout> <mega-ed-pub checkout> <IremM92_FX's fit files> <out> [step]: the kit for a Quartus fit
# of the whole cart (docs/06) on the owner's PC: <out> is a folder with mega-ed-pub/fpga laid out as krikzz's (his base,
# MIT), mapper/map_m92 (ours), mapper/lib_m92 (MiSTer's M92 files, GPL-2.0, the patched ones made here - the kit's copy
# only, never this repository's), fpga_pro/map_m92_<step> (krikzz's map_ssf project with map_m92 in its place) and
# build_m92_<step>.bat (double-click).
set -e
C=$(cd "$1" && pwd); K=$(cd "$2" && pwd); X=$(cd "$3" && pwd); O=$4; STEP=${5:-fit5}; H=$(cd "$(dirname "$0")" && pwd); R=$H/..
F=$O/mega-ed-pub/fpga; L=$F/mapper/lib_m92; P=$F/fpga_pro/map_m92_$STEP
rm -rf "$L" "$F/mapper/map_m92" "$P"; mkdir -p $L/nec_core $F/mapper/map_m92 $P
for f in m92_pkg.sv pal.sv jtframe_frac_cen.v m92_pic.sv ga21.sv ga22_linebuffer.sv ga23.sv ga23_sdram.sv ga23_shifter.sv ga23_layer.sv palram.sv; do cp $C/rtl/$f $L/; done
cp $C/rtl/nec_core/*.sv $C/rtl/nec_core/*.svh $C/rtl/nec_core/v33.qip $L/nec_core/ 2>/dev/null || true
cp $C/LICENSE $L/LICENSE-Arcade-IremM92_MiSTer-GPL2.txt
python3 $R/m92_cart_patch.py $C/rtl/m92.sv > $L/m92.sv
python3 $R/ga22_cart_patch.py $C/rtl/ga22.sv ${GA22_FLAGS:-} > $L/ga22.sv   # (GA22_FLAGS=--nocache: fit 10 without the column cache)
cp $R/rtl/m92_sram.sv $R/rtl/m92_psram.sv $R/rtl/m92_writer.sv $R/rtl/m92_window.sv $R/rtl/m92_sound_cart.sv $R/rtl/m92_cart_top.sv $R/rtl/m92_rom_cache.sv $L/
cp $X/dpramv_ext.sv $X/objram.sv $X/eeprom_stub.sv $X/cheat_stub.sv $L/
cp $R/mapper/map_m92/hub.sv $R/mapper/map_m92/map_m92.sv $F/mapper/map_m92/
cp $K/fpga/fpga_pro/map_ssf/mega-pro.qpf $K/fpga/fpga_pro/map_ssf/topcfg.sv $P/
mkdir -p $F/mapper/lib_base $F/mapper/map_ssf
cp $K/fpga/mapper/lib_base/*.sv $F/mapper/lib_base/; cp $K/fpga/mapper/map_ssf/*.sv $F/mapper/map_ssf/
cp $K/fpga/fpga_pro/top.sv $K/fpga/fpga_pro/hwc.sv $K/fpga/fpga_pro/clocks.sdc $F/fpga_pro/
cp $K/LICENSE $F/LICENSE-mega-ed-pub-MIT.txt
{ grep -v 'map_ssf/hub.sv' $K/fpga/fpga_pro/map_ssf/mega-pro.qsf
  echo "# R-Type Leo MD-FX docs/06: map_m92 in map_ssf's place, MiSTer's M92 core (lib_m92) beside it"
  echo "set_global_assignment -name SYSTEMVERILOG_FILE ../../mapper/map_m92/hub.sv"
  echo "set_global_assignment -name SYSTEMVERILOG_FILE ../../mapper/map_m92/map_m92.sv"
  for f in m92_pkg.sv pal.sv jtframe_frac_cen.v m92_pic.sv ga21.sv ga22_linebuffer.sv ga23.sv ga23_sdram.sv ga23_shifter.sv ga23_layer.sv palram.sv m92_rom_cache.sv m92.sv ga22.sv m92_sram.sv m92_psram.sv m92_writer.sv m92_window.sv m92_sound_cart.sv m92_cart_top.sv dpramv_ext.sv objram.sv eeprom_stub.sv cheat_stub.sv; do
    echo "set_global_assignment -name SYSTEMVERILOG_FILE ../../mapper/lib_m92/$f"; done
  echo "set_global_assignment -name QIP_FILE ../../mapper/lib_m92/nec_core/v33.qip"
  echo "set_global_assignment -name SDC_FILE m92.sdc"
} > $P/mega-pro.qsf
cat > $P/m92.sdc <<'SDC'
# m92.sdc - R-Type Leo MD-FX docs/06: the M92 core on the PLL's 40 MHz; krikzz's mapper on the 50 MHz CLK. The core
# meets the cart's bus only through m92_window.sv, which samples it three times before acting (asynchronous to both).
set_clock_groups -asynchronous -group [get_clocks {CLK}] -group [get_clocks {*pll_inst*}]
# (fit 15, docs/24) the SRAM's pins, against the core's clock. A write keeps WE, CE and the byte enables low for the
# whole clock (fit 10b's way: the only one the console has run without RAM test failures); the address and the data
# must change only after WE has risen: WE / CE / LB / UB out within 9.0 ns, the address and the data not before 9.5 ns
# nor after 11.5 ns (a read: 11.5 + 10 + the data's setup). (The numbers are the datasheet report's; the constraints
# see the same pins 3.74 ns later - fits 13, 14: the reference's own clock path - so 3.74 is added below.)
set c40 [get_clocks {*pll_inst*clk\[0\]}]
set_output_delay -clock $c40 -max [expr 25.0 - 9.0 - 3.74] [get_ports {SRM_WEn SRM_CEn SRM_LBn SRM_UBn}]
set_output_delay -clock $c40 -min 0.0 [get_ports {SRM_WEn SRM_CEn SRM_LBn SRM_UBn}]
set_output_delay -clock $c40 -max [expr 25.0 - 11.5 - 3.74] [get_ports {SRM_A[*] SRM_D[*] SRM_OEn}]
set_output_delay -clock $c40 -min [expr -(9.5 + 3.74)] [get_ports {SRM_A[*] SRM_D[*]}]
set_input_delay -clock $c40 -max 19.5 [get_ports {SRM_D[*]}]
set_input_delay -clock $c40 -min 6.0 [get_ports {SRM_D[*]}]
# the EverDrive's own MCU interface (pi_io on FCI_SCK) also reaches these pins: another clock, not these constraints
set_false_path -from [get_clocks {FCI_SCK}] -to [get_ports {SRM_*}]
set_false_path -from [get_ports {SRM_D[*]}] -to [get_clocks {FCI_SCK}]
SDC
cp $R/fit5/io.tcl $P/io.tcl
cat > $O/build_m92_$STEP.bat <<BAT
@echo off
rem R-Type Leo MD-FX (docs/06), $STEP: the whole cart - krikzz's map_ssf + the M92 core (SRAM, PSRAM, the picture
rem writer, the window). Builds once and copies the reports beside this file: m92_${STEP}.fit.summary.txt,
rem m92_${STEP}.sta.summary.txt, m92_${STEP}_build.log, and the core: m92_${STEP}_mega-pro.rbf.
set Q=S:\\KoboPort\\sega-toolchain-12.1\\sega\\altera_lite\\quartus\\bin64
cd /d %~dp0mega-ed-pub\\fpga\\fpga_pro
"%Q%\\quartus_sh.exe" --flow compile map_m92_$STEP/mega-pro > %~dp0m92_${STEP}_build.log 2>&1
copy /y map_m92_$STEP\\output_files\\mega-pro.fit.summary %~dp0m92_${STEP}.fit.summary.txt > nul
copy /y map_m92_$STEP\\output_files\\mega-pro.sta.summary %~dp0m92_${STEP}.sta.summary.txt > nul
copy /y map_m92_$STEP\\output_files\\mega-pro.map.summary %~dp0m92_${STEP}.map.summary.txt > nul
copy /y map_m92_$STEP\\output_files\\mega-pro.fit.rpt %~dp0m92_${STEP}.fit.rpt.txt > nul
copy /y map_m92_$STEP\\output_files\\mega-pro.rbf %~dp0m92_${STEP}_mega-pro.rbf > nul
cd map_m92_$STEP
"%Q%\\quartus_sta.exe" -t io.tcl %~dp0m92_${STEP}.io.txt > %~dp0m92_${STEP}_io.log 2>&1
echo done > %~dp0done_${STEP}.txt
BAT
sed -i 's/$/\r/' $O/build_m92_$STEP.bat
echo "kit in $O"
