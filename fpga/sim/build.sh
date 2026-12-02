#!/bin/bash
# build.sh <M92 core checkout> <build dir>: the bench on MiSTer's M92 core (MiSTer-devel/Arcade-IremM92_MiSTer).
#   (default)  the core as MiSTer has it, the SDRAM channels answered by tb.cpp (the reference)
#   CART=1     the core with the cart's SRAM and GA22, the SDRAM channels still tb.cpp's (docs/04)
#   CART2=1    the cart's whole core, fpga/rtl/m92_cart_top.sv: SRAM, PSRAM, GA22 - tb_cart.cpp
#   RAMSTAT=1  (with the default) count the RAMs' accesses
set -e
C="$1"; B="$2"; H="$(cd "$(dirname "$0")" && pwd)"
R="$C/rtl"
mkdir -p "$B"
# Verilator (not Quartus) refuses procedural assignments to a 'wire': m92.sv is built from a copy (the patch script).
P="$B/patched"; mkdir -p "$P"
TOP=m92; TB="$H/tb.cpp"; DEFS="-DPLAIN"; EXTRA=""; GA22="$R/ga22.sv"
if [ -n "$CART" ] || [ -n "$CART2" ]; then
  python3 "$H/../m92_cart_patch.py" "$R/m92.sv" > "$P/m92.sv"
  python3 "$H/../ga22_cart_patch.py" "$R/ga22.sv" > "$P/ga22.sv"
  GA22="$P/ga22.sv"; [ -n "$CORE_GA22" ] && GA22="$R/ga22.sv"     # CORE_GA22=1: the core's own GA22 (a test)
  EXTRA="$H/../rtl/m92_sram2.sv"
  DEFS="-DCART"; [ -n "$CORE_GA22" ] && DEFS="-DCART -DCORE_GA22 $XDEFS"
  ROMCACHE="$H/../rtl/m92_rom_cache.sv"
  if [ -n "$CART2" ]; then
    TOP=m92_cart_top; TB="$H/tb_cart.cpp"; DEFS="-DCART2"
    # (docs/37) GA23's tile rows asked for two tiles ahead (NO_GA23_AHEAD=1: MiSTer's)
    if [ -z "$NO_GA23_AHEAD" ]; then
      python3 "$H/../ga23_cart_patch.py" layer "$R/ga23_layer.sv" > "$P/ga23_layer.sv"
      python3 "$H/../ga23_cart_patch.py" sdram "$R/ga23_sdram.sv" > "$P/ga23_sdram.sv"
      GA23L="$P/ga23_layer.sv"; GA23S="$P/ga23_sdram.sv"
    fi
    EXTRA="$EXTRA $H/../rtl/m92_psram.sv $H/../rtl/m92_writer.sv $H/../rtl/m92_window.sv $H/../rtl/m92_stealrec.sv $H/../rtl/m92_cart_top.sv"
  fi
else
  python3 "$H/../m92_cart_patch.py" --plain "$R/m92.sv" > "$P/m92.sv"
fi
verilator --cc --exe --build -j 2 -O3 --x-assign fast --x-initial fast --noassert -Wno-fatal -Wno-lint -Wno-style \
  -Wno-TIMESCALEMOD -Wno-WIDTHEXPAND -Wno-WIDTHTRUNC -Wno-UNOPTFLAT -Wno-MULTIDRIVEN -Wno-CASEINCOMPLETE \
  "$H/debug.vlt" ${RAMSTAT:+-DRAMSTAT} ${VDEFS:-} --top-module $TOP --Mdir "$B" -CFLAGS "-O2" \
  -I"$R" -I"$R/nec_core" \
  "$R/m92_pkg.sv" "$R/nec_core/types.sv" "$R/nec_core/alu.sv" "$R/nec_core/nec_divider.sv" "$R/nec_core/bus_control_unit.sv" \
  "$R/nec_core/nec_decode.sv" "$R/nec_core/v33.sv" \
  "$P/m92.sv" "${ROMCACHE:-$R/rom_cache.sv}" "$R/pal.sv" "$R/m92_pic.sv" "$R/jtframe_frac_cen.v" \
  "$R/ga21.sv" "$GA22" "$R/ga22_linebuffer.sv" "$R/ga23.sv" "${GA23S:-$R/ga23_sdram.sv}" "$R/ga23_shifter.sv" "${GA23L:-$R/ga23_layer.sv}" \
  "$R/palram.sv" \
  "$H/sim_rams.sv" "$H/stubs.sv" "$H/../rtl/m92_sound_cart.sv" $EXTRA "$TB" -CFLAGS "$DEFS" -o tb
find "$B" -maxdepth 1 \( -name "*.o" -o -name "*.gch" -o -name "*.a" \) -delete   # the container's disk is small
echo "$B/tb"
