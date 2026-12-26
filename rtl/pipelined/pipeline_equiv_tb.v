// =====================================================================
// Cycle-accurate equivalence test:
//   emg_fpga_top_ref  = original verified design (renamed copy)
//   emg_fpga_top      = pipelined-RMS design
// Same random 8-channel stream into both. Every feature vector must
// match exactly, and arrive exactly RMS_LATENCY cycles after the ref.
// Compile with -P to choose ITER_PER_STAGE (see run_pipelined.sh).
// =====================================================================
`timescale 1ns/1ps
module pipeline_equiv_tb;

parameter ITER_PER_STAGE = 2;
localparam RMS_LATENCY = 16 / ITER_PER_STAGE + 1;
parameter  N_CYCLES = 80000;
localparam MAXW = 40000;

reg clk = 0, rst = 1, valid_in = 0;
reg [127:0] emg_in = 0;
always #5 clk = ~clk;

wire [127:0] mav_r, rms_r, mav_p, rms_p;
wire [159:0] wl_r, wl_p;
wire [39:0]  zc_r, zc_p;
wire fv_r, fv_p;

emg_fpga_top_ref REF (.clk(clk), .rst(rst), .valid_in(valid_in), .emg_in(emg_in),
    .mav_features(mav_r), .rms_features(rms_r), .wl_features(wl_r), .zc_features(zc_r),
    .feature_valid(fv_r));

emg_fpga_top #(.ITER_PER_STAGE(ITER_PER_STAGE)) DUT (.clk(clk), .rst(rst), .valid_in(valid_in), .emg_in(emg_in),
    .mav_features(mav_p), .rms_features(rms_p), .wl_features(wl_p), .zc_features(zc_p),
    .feature_valid(fv_p));

reg [455:0] ref_vec [0:MAXW-1];   // 128 MAV + 128 RMS + 160 WL + 40 ZC
integer     ref_t   [0:MAXW-1];
integer n_ref = 0, n_dut = 0, errors = 0, cyc = 0, ch, mode;

always @(posedge clk) begin
    #1;
    cyc = cyc + 1;
    if (fv_r) begin
        ref_vec[n_ref] = {mav_r, rms_r, wl_r, zc_r};
        ref_t[n_ref]   = cyc;
        n_ref = n_ref + 1;
    end
    if (fv_p) begin
        if (n_dut >= n_ref) begin
            errors = errors + 1;
            $display("ERROR: DUT vector %0d with no matching REF vector", n_dut);
        end
        else begin
            if ({mav_p, rms_p, wl_p, zc_p} !== ref_vec[n_dut]) begin
                errors = errors + 1;
                if (errors < 5) $display("ERROR: window %0d feature mismatch", n_dut);
            end
            if (cyc - ref_t[n_dut] != RMS_LATENCY) begin
                errors = errors + 1;
                if (errors < 5) $display("ERROR: window %0d latency %0d, expected %0d",
                                         n_dut, cyc - ref_t[n_dut], RMS_LATENCY);
            end
        end
        n_dut = n_dut + 1;
    end
end

initial begin
    repeat (3) @(posedge clk);
    @(negedge clk) rst = 0;
    while (cyc < N_CYCLES) begin
        @(negedge clk);
        // traffic pattern changes every 5000 cycles:
        // 0 = continuous valid, 1 = random gaps, 2 = sparse
        mode = (cyc / 5000) % 3;
        case (mode)
            0: valid_in = 1;
            1: valid_in = ($random % 4) != 0;
            default: valid_in = ($random % 8) == 0;
        endcase
        for (ch = 0; ch < 8; ch = ch + 1) begin
            case ($random % 16)
                0: emg_in[ch*16 +: 16] = 16'h8000;    // -32768
                1: emg_in[ch*16 +: 16] = 16'h7FFF;    // +32767
                2: emg_in[ch*16 +: 16] = 16'h0000;
                default: emg_in[ch*16 +: 16] = $random;
            endcase
        end
    end
    @(negedge clk) valid_in = 0;
    repeat (RMS_LATENCY + 5) @(posedge clk);
    #2;
    if (n_dut != n_ref) begin
        errors = errors + 1;
        $display("ERROR: REF produced %0d vectors, DUT %0d", n_ref, n_dut);
    end
    $display("PIPELINE EQUIVALENCE (ITER_PER_STAGE=%0d, +%0d cycles): %0d windows compared, %0d errors",
             ITER_PER_STAGE, RMS_LATENCY, n_ref, errors);
    if (errors != 0) $fatal(1);
    $finish;
end

endmodule
