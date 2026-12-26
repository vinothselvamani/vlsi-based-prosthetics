// =====================================================================
// 8-channel EMG feature extractor - pipelined RMS version
//
// Same ports as the original emg_fpga_top. Because RMS now takes
// RMS_LATENCY extra cycles, the MAV/WL/ZC "valid" pulses are delayed by
// the same amount so feature_valid still marks one complete, aligned
// 32-feature vector. MAV/WL/ZC outputs are registers that hold their
// value for the whole next window, so they need no delay themselves.
// =====================================================================
module emg_fpga_top #(
    parameter ITER_PER_STAGE = 2,
    parameter RMS_LATENCY    = 16 / ITER_PER_STAGE + 1
) (
    input wire clk,
    input wire rst,
    input wire valid_in,

    input wire [127:0] emg_in,

    output wire [127:0] mav_features,
    output wire [127:0] rms_features,
    output wire [159:0] wl_features,
    output wire [39:0] zc_features,

    output wire feature_valid
);

wire [7:0] mav_valid;
wire [7:0] rms_valid;
wire [7:0] wl_valid;
wire [7:0] zc_valid;

genvar ch;

generate
    for (ch = 0; ch < 8; ch = ch + 1) begin : CHANNEL

        wire signed [15:0] sample;

        assign sample = emg_in[ch*16 +: 16];

        mav mav_unit (
            .clk(clk),
            .rst(rst),
            .valid_in(valid_in),
            .emg_in(sample),
            .mav_out(mav_features[ch*16 +: 16]),
            .valid_out(mav_valid[ch])
        );

        rms #(.ITER_PER_STAGE(ITER_PER_STAGE)) rms_unit (
            .clk(clk),
            .rst(rst),
            .valid_in(valid_in),
            .emg_in(sample),
            .rms_out(rms_features[ch*16 +: 16]),
            .valid_out(rms_valid[ch])
        );

        wl wl_unit (
            .clk(clk),
            .rst(rst),
            .valid_in(valid_in),
            .emg_in(sample),
            .wl_out(wl_features[ch*20 +: 20]),
            .valid_out(wl_valid[ch])
        );

        zc zc_unit (
            .clk(clk),
            .rst(rst),
            .valid_in(valid_in),
            .emg_in(sample),
            .zc_out(zc_features[ch*5 +: 5]),
            .valid_out(zc_valid[ch])
        );

    end
endgenerate

// Delay the MAV/WL/ZC valid pulse to line up with the RMS result
reg [RMS_LATENCY-1:0] other_valid_dly;

always @(posedge clk or posedge rst) begin
    if (rst)
        other_valid_dly <= 0;
    else
        other_valid_dly <= {other_valid_dly[RMS_LATENCY-2:0],
                            (&mav_valid) & (&wl_valid) & (&zc_valid)};
end

assign feature_valid =
    other_valid_dly[RMS_LATENCY-1] &
    (&rms_valid);

endmodule
