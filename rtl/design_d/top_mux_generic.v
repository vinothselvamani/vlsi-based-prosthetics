// Place-and-route wrapper used for EVERY design (A-D): registered inputs,
// all channels present, one registered 20-bit read-out word selected by sel.
// `CORE is the extractor; for D the input registers are inside the core.
module top_mux_generic #(parameter CH = 8, parameter AW = $clog2(CH*4)) (
    input wire clk, input wire rst, input wire valid_in, input wire [CH*16-1:0] emg_in,
    input wire [AW-1:0] sel, output reg [19:0] dout, output reg feature_valid);
wire [CH*16-1:0] mav, rms; wire [CH*20-1:0] wl; wire [CH*5-1:0] zc; wire fv;
`ifdef INPUT_REG_IN_CORE
wire vi = valid_in; wire [CH*16-1:0] xi = emg_in;
`else
reg vi; reg [CH*16-1:0] xi;
always @(posedge clk or posedge rst) if (rst) begin vi <= 0; xi <= 0; end else begin vi <= valid_in; xi <= emg_in; end
`endif
`CORE #(.CH(CH)) core (.clk(clk), .rst(rst), .valid_in(vi), .emg_in(xi), .mav_features(mav), .rms_features(rms), .wl_features(wl), .zc_features(zc), .feature_valid(fv));
reg [AW-1:0] s; wire [19:0] words [0:CH*4-1];
genvar c;
generate for (c = 0; c < CH; c = c + 1) begin : W
    assign words[4*c+0] = {4'b0, mav[c*16 +: 16]};
    assign words[4*c+1] = {4'b0, rms[c*16 +: 16]};
    assign words[4*c+2] = wl[c*20 +: 20];
    assign words[4*c+3] = {15'b0, zc[c*5 +: 5]};
end endgenerate
always @(posedge clk or posedge rst)
    if (rst) begin s <= 0; dout <= 0; feature_valid <= 0; end
    else     begin s <= sel; dout <= words[s]; feature_valid <= fv; end
endmodule
