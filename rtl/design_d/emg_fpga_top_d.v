// =====================================================================
// Design D: N-channel EMG feature extractor with registered inputs,
// registered square in rms_d, and pipelined square root.
// mav.v, wl.v and zc.v are the original, unchanged modules.
// Feature vector: 16/ITER_PER_STAGE + 3 cycles after the original design.
// =====================================================================
module emg_fpga_top_d #(
    parameter CH             = 8,
    parameter ITER_PER_STAGE = 2,
    parameter RMS_LATENCY    = 16 / ITER_PER_STAGE + 2
) (
    input  wire              clk,
    input  wire              rst,
    input  wire              valid_in,
    input  wire [CH*16-1:0]  emg_in,
    output wire [CH*16-1:0]  mav_features,
    output wire [CH*16-1:0]  rms_features,
    output wire [CH*20-1:0]  wl_features,
    output wire [CH*5-1:0]   zc_features,
    output wire              feature_valid
);

// input registers
reg             v;
reg [CH*16-1:0] x;
always @(posedge clk or posedge rst) begin
    if (rst) begin v <= 0; x <= 0; end
    else     begin v <= valid_in; x <= emg_in; end
end

wire [CH-1:0] mav_valid, rms_valid, wl_valid, zc_valid;
genvar ch;
generate
    for (ch = 0; ch < CH; ch = ch + 1) begin : CHANNEL
        wire signed [15:0] sample = x[ch*16 +: 16];
        mav mav_unit (.clk(clk), .rst(rst), .valid_in(v), .emg_in(sample),
                      .mav_out(mav_features[ch*16 +: 16]), .valid_out(mav_valid[ch]));
        rms_d #(.ITER_PER_STAGE(ITER_PER_STAGE)) rms_unit (.clk(clk), .rst(rst), .valid_in(v), .emg_in(sample),
                      .rms_out(rms_features[ch*16 +: 16]), .valid_out(rms_valid[ch]));
        wl  wl_unit  (.clk(clk), .rst(rst), .valid_in(v), .emg_in(sample),
                      .wl_out(wl_features[ch*20 +: 20]), .valid_out(wl_valid[ch]));
        zc  zc_unit  (.clk(clk), .rst(rst), .valid_in(v), .emg_in(sample),
                      .zc_out(zc_features[ch*5 +: 5]), .valid_out(zc_valid[ch]));
    end
endgenerate

reg [RMS_LATENCY-1:0] dly;
always @(posedge clk or posedge rst) begin
    if (rst) dly <= 0;
    else     dly <= {dly[RMS_LATENCY-2:0], (&mav_valid) & (&wl_valid) & (&zc_valid)};
end
assign feature_valid = dly[RMS_LATENCY-1] & (&rms_valid);

endmodule
