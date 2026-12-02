#!/usr/bin/env python3
"""ga23_cart_patch.py layer|sdram <MiSTer M92 core>/rtl/ga23_layer.sv|ga23_sdram.sv > the cart's copy
MiSTer's GA23 (GPL-2.0, Martin Donlon) with a tile row asked for two tiles ahead (docs/37).

MiSTer's layer asks for a tile's row at a load and the shifter takes whatever is in the row register at the next load,
8 pixels (48 clocks) later. A row the memory gives later than that is not waited for: the shifter takes the previous
tile's row again and the layer draws it 8 pixels to the right - the dashes the console shows (docs/37: matched pixel for
pixel, a shift of 7-9). On the cart the tile rows come from the PSRAM, shared with the CPU, the sprites and the mapper's
steals; 48 clocks is not always enough there.

layer: the attribute is read one tile ahead (x + 8, x - 8 in NL), the row asked for at once, and kept in one of two
slots (by the request's parity) when it comes; the shifter takes the row asked for two loads before, and the palette,
priority, flip and offset one load later than MiSTer's. With every row in time the pictures are MiSTer's, clock for
clock (the same tile, the same load); a row now has 96 clocks.
sdram: each layer may have two rows waiting (MiSTer's keeps one: a second request while the first was waiting was lost).
Everything else in the files is MiSTer's."""
import sys
which, path = sys.argv[1], sys.argv[2]
s = open(path).read()

def rep(a, b):
    global s
    assert s.count(a) == 1, a
    s = s.replace(a, b)

if which == 'layer':
    rep("wire [9:0] x = x_base + ( en_rowscroll ? rowscroll : x_ofs );\n"
        "wire [6:0] tile_x = NL ? ( x[9:3] - ( wide ? 7'd32 : 7'd0) ) : ( x[9:3] + ( wide ? 7'd32 : 7'd0) );",
        "wire [9:0] x_now = x_base + ( en_rowscroll ? rowscroll : x_ofs );\n"
        "// (cart, ga23_cart_patch.py) the attribute of the next tile: its row is asked for a load sooner\n"
        "wire [9:0] x = NL ? x_now - 10'd8 : x_now + 10'd8;\n"
        "wire [6:0] tile_x = NL ? ( x[9:3] - ( wide ? 7'd32 : 7'd0) ) : ( x[9:3] + ( wide ? 7'd32 : 7'd0) );")
    rep("reg [2:0] offset;\n",
        "reg [2:0] offset;\n"
        "// (cart) a load's attributes wait a load (s1). The rows: two slots, by the request's number (q_seq, asked;\n"
        "// r_seq, come); at most two asked and not come (a third load asks for nothing: its tile shows a stale row, as\n"
        "// MiSTer's late one); the shifter takes the row asked for two loads before (seq_m2)\n"
        "reg [1:0] prio_s1; reg [6:0] palette_s1; reg flip_x_s1; reg [2:0] offset_s1;\n"
        "reg [31:0] slot [2];\n"
        "reg [1:0] q_seq = 2'd0, r_seq = 2'd0, seq_m1 = 2'd0, seq_m2 = 2'd0;\n"
        "wire [1:0] outst = q_seq - r_seq;\n"
        "always_ff @(posedge clk) if (sdr_rdy) begin slot[r_seq[0]] <= sdr_data; r_seq <= r_seq + 2'd1; end\n"
        "wire [31:0] row_in = slot[seq_m2[0]];\n")
    rep("            sdr_req <= 1;\n"
        "            palette <= attrib[6:0];\n"
        "            prio <= attrib[8:7];\n"
        "            flip_x <= attrib[9] ^ NL;\n"
        "            offset <= x[2:0] ^ {3{NL}};\n",
        "            sdr_req <= outst < 2'd2;\n"
        "            if (outst < 2'd2) q_seq <= q_seq + 2'd1;\n"
        "            seq_m1 <= q_seq; seq_m2 <= seq_m1;\n"
        "            palette_s1 <= attrib[6:0]; palette <= palette_s1;\n"
        "            prio_s1 <= attrib[8:7]; prio <= prio_s1;\n"
        "            flip_x_s1 <= attrib[9] ^ NL; flip_x <= flip_x_s1;\n"
        "            offset_s1 <= x[2:0] ^ {3{NL}}; offset <= offset_s1;\n")
    rep("    .row(sdr_data),", "    .row(row_in),")
elif which == 'sdram':
    for c in 'abc':
        rep("reg req_%s_2 = 0;\n" % c, "reg req_%s_2 = 0;\nreg req_%s_3 = 0; reg [24:0] addr_%s_3;   // (cart) a second row waiting\n" % (c, c, c))
        rep("    if (req_%s & ~req_%s_2) begin\n"
            "        req_%s_2 <= 1;\n"
            "        addr_%s_2 <= REGION_TILE.base_addr[24:0] | addr_%s;\n"
            "    end\n" % (c, c, c, c, c),
            ("    // (cart) the second waits behind the first, in order\n"
             "    if (!req_X_2 && req_X_3) begin req_X_2 <= 1; addr_X_2 <= addr_X_3; req_X_3 <= 0; end\n"
             "    if (req_X) begin\n"
             "        if (!req_X_2 && !req_X_3) begin req_X_2 <= 1; addr_X_2 <= REGION_TILE.base_addr[24:0] | addr_X; end\n"
             "        else begin req_X_3 <= 1; addr_X_3 <= REGION_TILE.base_addr[24:0] | addr_X; end\n"
             "    end\n").replace('X', c))
else:
    sys.exit('layer or sdram')
s = s.replace("module ga23_layer(", "// (cart) patched by fpga/ga23_cart_patch.py - see there\nmodule ga23_layer(", 1)
s = s.replace("module ga23_sdram(", "// (cart) patched by fpga/ga23_cart_patch.py - see there\nmodule ga23_sdram(", 1)
sys.stdout.write(s)
