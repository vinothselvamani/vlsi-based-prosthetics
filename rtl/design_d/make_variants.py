"""Builds rms_d.v (from pipelined_rtl/rms.v) and the A/B/C cores used for timing. argv: fpga_synthesis dir, work dir"""
import sys, os
B, W = sys.argv[1:3]
rd = lambda p: open(os.path.join(B, p), encoding="utf-8").read().replace("\r\n", "\n")
def one(s, a, b):
    assert s.count(a) == 1, (s.count(a), a)
    return s.replace(a, b)
r = rd("pipelined_rtl/rms.v")
d = one(r, "module rms #(", "module rms_d #(")
d = one(d, "wire signed [31:0] square;", "reg  signed [31:0] square;      // registered product\nreg                valid_r;     // valid_in delayed with it")
d = one(d, "assign square = emg_in * emg_in;", "always @(posedge clk or posedge rst) begin\n    if (rst) begin square <= 0; valid_r <= 0; end\n    else     begin square <= emg_in * emg_in; valid_r <= valid_in; end\nend")
d = one(d, "if (valid_in) begin", "if (valid_r) begin")
d = one(d, "// RMS feature - pipelined integer square root", "// RMS feature - design D: registered square + pipelined integer square root\n// (generated from pipelined_rtl/rms.v by make_variants.py; one extra cycle)")
open(os.path.join(B, "design_d_rtl", "rms_d.v"), "w", newline="\n").write(d); open(os.path.join(W, "rms_d.v"), "w").write(d)
n = rd("scaling_rtl/emg_fpga_top_n.v")
c = n.replace("module emg_fpga_top_n", "module core_c"); open(os.path.join(W, "core_c.v"), "w").write(c)
ab = one(n, "module emg_fpga_top_n", "module core_ab")
ab = one(ab, "rms #(.ITER_PER_STAGE(ITER_PER_STAGE)) rms_unit", "rms rms_unit")
i = ab.index("reg [RMS_LATENCY-1:0]"); j = ab.index("endmodule")
ab = ab[:i] + "assign feature_valid = (&mav_valid) & (&rms_valid) & (&wl_valid) & (&zc_valid);\n\n" + ab[j:]
open(os.path.join(W, "core_ab.v"), "w").write(ab)
for src, dst in (("verilog_from_chats/rms.v", "rms_a.v"), ("optimized_rtl/rms.v", "rms_b.v"), ("pipelined_rtl/rms.v", "rms_c.v")):
    open(os.path.join(W, dst), "w").write(rd(src))
for f in ("mav", "wl", "zc", "emg_fpga_top"): open(os.path.join(W, f + ".v"), "w").write(rd(f"verilog_from_chats/{f}.v"))
for f in ("design_d_rtl/emg_fpga_top_d.v", "design_d_rtl/d_equiv_tb.v", "design_d_rtl/top_mux_generic.v", "real_emg_check/real_emg_tb.v"):
    open(os.path.join(W, os.path.basename(f)), "w").write(rd(f))
