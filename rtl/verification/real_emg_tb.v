// Streams 16-sample, 8-channel windows from emg.hex through the pipelined
// emg_fpga_top and writes every feature vector to rtl_features.csv.
`timescale 1ns/1ps
module real_emg_tb;
reg clk = 0, rst = 1, valid_in = 0;
reg [127:0] emg_in = 0;
always #5 clk = ~clk;
wire [127:0] mav, rms; wire [159:0] wl; wire [39:0] zc; wire fv;
emg_fpga_top dut (.clk(clk), .rst(rst), .valid_in(valid_in), .emg_in(emg_in),
    .mav_features(mav), .rms_features(rms), .wl_features(wl), .zc_features(zc), .feature_valid(fv));

integer fin, fout, r, c, nvec = 0;
reg [127:0] w;
initial begin
    fin = $fopen("emg.hex", "r"); fout = $fopen("rtl_features.csv", "w");
    if (fin == 0) begin $display("cannot open emg.hex"); $finish; end
    #12 rst = 0;
    r = $fscanf(fin, "%h\n", w);
    while (r == 1) begin
        @(negedge clk); valid_in = 1; emg_in = w;
        r = $fscanf(fin, "%h\n", w);
    end
    @(negedge clk); valid_in = 0;
    repeat (40) @(posedge clk);
    $display("RTL vectors: %0d", nvec);
    $fclose(fout); $finish;
end
always @(posedge clk) begin
    #1;
    if (fv) begin
        nvec = nvec + 1;
        for (c = 0; c < 8; c = c + 1)
            $fdisplay(fout, "%0d,%0d,%0d,%0d", mav[c*16 +: 16], rms[c*16 +: 16], wl[c*20 +: 20], zc[c*5 +: 5]);
    end
end
endmodule
