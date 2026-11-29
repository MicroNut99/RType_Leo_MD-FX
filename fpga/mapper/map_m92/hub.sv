// hub.sv - krikzz's map_ssf hub (mega-ed-pub 7064f45, MIT) with map_m92 in map_ssf's place (R-Type Leo MD-FX docs/06)
`include "../lib_base/defs.sv"

module map_hub(

	input  MapIn mai,
	output MapOut mout
);

	assign mout =
	mai.cfg.map_idx == `MAP_SSF ? mout_ssf :
										   mout_nom;

	MapOut mout_nom;
	map_nom nom_inst(mai, mout_nom);

	MapOut mout_ssf;
	map_m92 ssf_inst(mai, mout_ssf);

endmodule
