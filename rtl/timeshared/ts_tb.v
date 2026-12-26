// Feeds emg.hex (one line = 8 channels of one time step) to ts_feat channel by channel
// (8 cycles per time step, one sample per cycle) and dumps every feature vector.
`timescale 1ns/1ps
module ts_tb;
reg clk = 0, rst = 1, valid_in = 0; reg [2:0] ch = 0; reg signed [15:0] x = 0;
always #5 clk = ~clk;
wire [127:0] mav, rms; wire [159:0] wl; wire [39:0] zc; wire fv;
ts_feat #(.ZC_DB(`ZCDB)) dut (.clk(clk), .rst(rst), .valid_in(valid_in), .ch(ch), .x(x), .mav_o(mav), .rms_o(rms), .wl_o(wl), .zc_o(zc), .fv(fv));
integer fin, fout, r, c, cc, n = 0; reg [127:0] w;
initial begin
    fin = $fopen("emg.hex", "r"); fout = $fopen("ts_features.csv", "w"); #12 rst = 0;
    r = $fscanf(fin, "%h\n", w);
    while (r == 1) begin
        for (c = 0; c < 8; c = c + 1) begin @(negedge clk); valid_in = 1; ch = c; x = w[c*16 +: 16]; end
        r = $fscanf(fin, "%h\n", w);
    end
    @(negedge clk); valid_in = 0; repeat (200) @(posedge clk);
    $display("TS vectors: %0d", n); $fclose(fout); $finish;
end
always @(posedge clk) begin #1;
    if (fv) begin n = n + 1; for (cc = 0; cc < 8; cc = cc + 1) $fdisplay(fout, "%0d,%0d,%0d,%0d", mav[cc*16 +: 16], rms[cc*16 +: 16], wl[cc*20 +: 20], zc[cc*5 +: 5]); end
end
endmodule
