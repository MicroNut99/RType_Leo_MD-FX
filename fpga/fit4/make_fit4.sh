#!/bin/bash
# make_fit4.sh <M92 core checkout> <out dir>: fit 4's files - gen/ (MiSTer's m92.sv and ga22.sv through the cart's patch
# scripts: GPL-2.0 copies, kept out of this repository) and rtl/ (ours). The owner's PC: RType_Leo_MD-FX\fpga\fit4\.
set -e
C="$1"; O="$2"; H="$(cd "$(dirname "$0")" && pwd)"
mkdir -p "$O/gen" "$O/rtl"
python3 "$H/../m92_cart_patch.py" "$C/rtl/m92.sv" > "$O/gen/m92.sv"
python3 "$H/../ga22_cart_patch.py" "$C/rtl/ga22.sv" > "$O/gen/ga22.sv"
cp "$H/../rtl/m92_sram.sv" "$H/../rtl/m92_psram.sv" "$H/../rtl/m92_cart_top.sv" "$H/../rtl/m92_sound_cart.sv" "$O/rtl/"
cp "$H/m92cart.qpf" "$H/m92cart.qsf" "$H/m92cart.sdc" "$H/build_fit4.bat" "$O/"
