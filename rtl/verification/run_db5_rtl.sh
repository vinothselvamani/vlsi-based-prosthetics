#!/usr/bin/env bash
# Run DB5 16-sample windows through design D (plain ZC) and through feat_top with dead-band ZC.
source "$HOME/oss-cad-suite/environment"
B="$(cd "$(dirname "$0")" && pwd)"; W="$HOME/db5_rtl"; mkdir -p "$W"; cd "$W"
cp "$HOME"/feature_cost/{mav,wl,zc,rms_d,feat_top,real_d_tb}.v "$HOME"/design_d/emg_fpga_top_d.v .; cp "$B/db5.hex" emg.hex
iverilog -g2012 -o simd mav.v wl.v zc.v rms_d.v emg_fpga_top_d.v real_d_tb.v && vvp -n simd | grep RTL && cp rtl_features.csv "$B/db5_rtl_D.csv"
sed "s/emg_fpga_top_d dut/feat_top #(.ZC_DB(1)) dut/" real_d_tb.v > tb_db.v
iverilog -g2012 -o simz mav.v wl.v zc.v rms_d.v feat_top.v tb_db.v && vvp -n simz | grep RTL && cp rtl_features.csv "$B/db5_rtl_ZCdb.csv"
