module emg_fpga_top (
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

        rms rms_unit (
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

assign feature_valid =
    (&mav_valid) &
    (&rms_valid) &
    (&wl_valid) &
    (&zc_valid);

endmodule
