#!/bin/bash
# build.sh <M92 core checkout> <build dir>: the bench (tb.cpp) on MiSTer's M92 core, the cart's stubs, sim RAMs.
set -e
C="$1"; B="$2"; H="$(cd "$(dirname "$0")" && pwd)"
EXTRA=""; DEFS="-DPLAIN"
mkdir -p "$B"
R="$C/rtl"
# Verilator (not Quartus) refuses procedural assignments to a 'wire': m92.sv is built from a copy (the patch script).
P="$B/patched"; mkdir -p "$P"
if [ -n "$CART" ]; then
  # the cart's version: m92.sv patched (fpga/m92_cart_patch.py), the RAMs in the SRAM (fpga/rtl/m92_sram.sv)
  python3 "$H/../m92_cart_patch.py" "$R/m92.sv" > "$P/m92.sv"
  EXTRA="$H/../rtl/m92_sram.sv"
  DEFS="-DCART"
else
  # the reference: the core as MiSTer has it, only the bench's view added (m92_cart_patch.py --plain)
  python3 "$H/../m92_cart_patch.py" --plain "$R/m92.sv" > "$P/m92.sv"
fi
verilator --cc --exe --build -j 2 -O3 --x-assign fast --x-initial fast --noassert -Wno-fatal -Wno-lint -Wno-style \
  -Wno-TIMESCALEMOD -Wno-WIDTHEXPAND -Wno-WIDTHTRUNC -Wno-UNOPTFLAT -Wno-MULTIDRIVEN -Wno-CASEINCOMPLETE \
  ${RAMSTAT:+-DRAMSTAT} --top-module m92 --Mdir "$B" -CFLAGS "-O2" \
  -I"$R" -I"$R/nec_core" \
  "$R/m92_pkg.sv" "$R/nec_core/types.sv" "$R/nec_core/alu.sv" "$R/nec_core/nec_divider.sv" "$R/nec_core/bus_control_unit.sv" \
  "$R/nec_core/nec_decode.sv" "$R/nec_core/v33.sv" \
  "$P/m92.sv" "$R/rom_cache.sv" "$R/pal.sv" "$R/m92_pic.sv" "$R/jtframe_frac_cen.v" \
  "$R/ga21.sv" "$R/ga22.sv" "$R/ga22_linebuffer.sv" "$R/ga23.sv" "$R/ga23_sdram.sv" "$R/ga23_shifter.sv" "$R/ga23_layer.sv" \
  "$R/palram.sv" \
  "$H/sim_rams.sv" "$H/stubs.sv" $EXTRA "$H/tb.cpp" -CFLAGS "$DEFS" -o tb
find "$B" -maxdepth 1 \( -name "*.o" -o -name "*.gch" -o -name "*.a" \) -delete   # the container's disk is small
echo "$B/tb"
