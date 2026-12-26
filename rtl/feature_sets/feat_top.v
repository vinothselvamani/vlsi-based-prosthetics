// Configurable N-channel extractor: each feature can be left out.
// Registered inputs; same modules as design D (rms_d) or the reused-stage RMS (rms_e).
`ifndef RMS_MOD
`define RMS_MOD rms_d
`endif
module feat_top #(parameter CH = 8, parameter EN_MAV = 1, parameter EN_RMS = 1, parameter EN_WL = 1, parameter EN_ZC = 1, parameter ZC_DB = 0)
( input wire clk, input wire rst, input wire valid_in, input wire [CH*16-1:0] emg_in,
  output wire [CH*16-1:0] mav_features, output wire [CH*16-1:0] rms_features,
  output wire [CH*20-1:0] wl_features, output wire [CH*5-1:0] zc_features, output wire feature_valid );
localparam LAT = EN_RMS ? 10 : 0;
reg v; reg [CH*16-1:0] x;
always @(posedge clk or posedge rst) if (rst) begin v <= 0; x <= 0; end else begin v <= valid_in; x <= emg_in; end
wire [CH-1:0] vm, vr, vw, vz;
genvar c;
generate for (c = 0; c < CH; c = c + 1) begin : C
    wire signed [15:0] s = x[c*16 +: 16];
    if (EN_MAV) mav m (.clk(clk), .rst(rst), .valid_in(v), .emg_in(s), .mav_out(mav_features[c*16 +: 16]), .valid_out(vm[c])); else begin assign mav_features[c*16 +: 16] = 0; assign vm[c] = 1'b1; end
    if (EN_RMS) `RMS_MOD #(.ITER_PER_STAGE(2)) r (.clk(clk), .rst(rst), .valid_in(v), .emg_in(s), .rms_out(rms_features[c*16 +: 16]), .valid_out(vr[c])); else begin assign rms_features[c*16 +: 16] = 0; assign vr[c] = 1'b1; end
    if (EN_WL) wl w (.clk(clk), .rst(rst), .valid_in(v), .emg_in(s), .wl_out(wl_features[c*20 +: 20]), .valid_out(vw[c])); else begin assign wl_features[c*20 +: 20] = 0; assign vw[c] = 1'b1; end
    if (EN_ZC) begin
        if (ZC_DB) zc_db z (.clk(clk), .rst(rst), .valid_in(v), .emg_in(s), .zc_out(zc_features[c*5 +: 5]), .valid_out(vz[c]));
        else       zc    z (.clk(clk), .rst(rst), .valid_in(v), .emg_in(s), .zc_out(zc_features[c*5 +: 5]), .valid_out(vz[c]));
    end else begin assign zc_features[c*5 +: 5] = 0; assign vz[c] = 1'b1; end
end endgenerate
wire others = (&vm) & (&vw) & (&vz);
generate
if (EN_RMS && (EN_MAV || EN_WL || EN_ZC)) begin : D
    reg [LAT-1:0] dly;
    always @(posedge clk or posedge rst) if (rst) dly <= 0; else dly <= {dly[LAT-2:0], others};
    assign feature_valid = dly[LAT-1] & (&vr);
end else if (EN_RMS) begin : R assign feature_valid = &vr; end
else begin : O assign feature_valid = others; end
endgenerate
endmodule

// Zero crossings with a dead band: count a sign change only if |x[n]-x[n-1]| >= TH.
module zc_db #(parameter TH = 2048) ( input wire clk, input wire rst, input wire valid_in, input wire signed [15:0] emg_in, output reg [4:0] zc_out, output reg valid_out );
reg signed [15:0] prev; reg [3:0] count; reg [4:0] n;
wire signed [16:0] d = {emg_in[15], emg_in} - {prev[15], prev};
wire [16:0] ad = d[16] ? -d : d;
wire hit = (prev[15] != emg_in[15]) && (ad >= TH);
always @(posedge clk or posedge rst)
    if (rst) begin prev <= 0; count <= 0; n <= 0; zc_out <= 0; valid_out <= 0; end
    else begin
        valid_out <= 0;
        if (valid_in) begin
            prev <= emg_in;
            if (count == 0) begin n <= 0; count <= 1; end
            else if (count == 15) begin zc_out <= n + hit; n <= 0; count <= 0; valid_out <= 1; end
            else begin n <= n + hit; count <= count + 1; end
        end
    end
endmodule
