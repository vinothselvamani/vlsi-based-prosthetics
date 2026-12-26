// Design D vs original design A: same vectors, in order, with a fixed delay.
`timescale 1ns/1ps
module d_equiv_tb;
parameter ITER_PER_STAGE = 2;
localparam LAT = 16 / ITER_PER_STAGE + 3;
reg clk = 0, rst = 1, valid_in = 0; reg [127:0] emg_in = 0;
always #5 clk = ~clk;
wire [127:0] ma, ra, md, rd; wire [159:0] wa, wd; wire [39:0] za, zd; wire fa, fd;
emg_fpga_top a (.clk(clk), .rst(rst), .valid_in(valid_in), .emg_in(emg_in), .mav_features(ma), .rms_features(ra), .wl_features(wa), .zc_features(za), .feature_valid(fa));
emg_fpga_top_d #(.CH(8), .ITER_PER_STAGE(ITER_PER_STAGE)) d (.clk(clk), .rst(rst), .valid_in(valid_in), .emg_in(emg_in), .mav_features(md), .rms_features(rd), .wl_features(wd), .zc_features(zd), .feature_valid(fd));

reg [455:0] q [0:8191]; integer tq [0:8191];
integer wr = 0, rp = 0, err = 0, laterr = 0, cyc = 0, i, k, mode;
always @(posedge clk) begin
    #1; cyc = cyc + 1;
    if (fa) begin q[wr] = {ma, ra, wa, za}; tq[wr] = cyc; wr = wr + 1; end
    if (fd) begin
        if (rp >= wr || q[rp] !== {md, rd, wd, zd}) err = err + 1;
        else if (cyc - tq[rp] != LAT) laterr = laterr + 1;
        rp = rp + 1;
    end
end
initial begin
    #12 rst = 0;
    for (i = 0; i < 60000; i = i + 1) begin
        @(negedge clk); mode = (i / 5000) % 4;
        valid_in = (mode == 0) ? 1 : (mode == 1) ? (($random & 3) != 0) : (mode == 2) ? (($random & 7) == 0) : 1;
        for (k = 0; k < 8; k = k + 1)
            emg_in[k*16 +: 16] = (mode == 3) ? ((($random & 3) == 0) ? 16'h8000 : (($random & 1) ? 16'h7fff : 16'h0000)) : $random;
    end
    @(negedge clk) valid_in = 0; repeat (60) @(posedge clk); #2;
    $display("D EQUIVALENCE (ITER=%0d, +%0d cycles): %0d vectors from A, %0d from D, %0d value errors, %0d latency errors", ITER_PER_STAGE, LAT, wr, rp, err, laterr);
    $finish;
end
endmodule
