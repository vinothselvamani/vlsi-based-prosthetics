#!/usr/bin/env bash
# =====================================================================
# Channel-scaling study for the pipelined EMG feature extractor
#   1. equivalence: emg_fpga_top_n (CH=8) vs pipelined emg_fpga_top
#   2. synthesis (resources) for CH = 4, 8, 16, 32, 64
#   3. FULL-DESIGN place & route + timing for CH = 4, 8, 16
#      (output-multiplexed wrapper, so the I/O fits the package)
# Needs: yosys, nextpnr-ecp5, iverilog (OSS CAD Suite, same as before)
# Usage:  cd fpga_synthesis && bash run_scaling.sh
# Output: ~/fpga_scaling/results/SCALING_SUMMARY.txt  (send this file back)
# =====================================================================
set -euo pipefail

BASE="${BASE:-$(cd "$(dirname "$0")" && pwd)}"
WORK="${WORK:-$HOME/fpga_scaling}"
SYNTH_OPTS="-nodffe -nowidelut -dff"      # same options as the earlier runs
DEVICE=85k; PACKAGE=CABGA381; SPEED=6; FREQ=100; IPS=2

rm -rf "$WORK"; mkdir -p "$WORK"/{src,logs,results}
cp "$BASE"/verilog_from_chats/{mav,wl,zc}.v "$BASE"/pipelined_rtl/{rms,emg_fpga_top}.v \
   "$BASE"/scaling_rtl/*.v "$WORK/src/"
for f in "$WORK"/src/*.v; do sed -i 's/\r$//' "$f"; done
S="$WORK/src"
COMMON="$S/mav.v $S/wl.v $S/zc.v $S/rms.v"
OUT="$WORK/results/SCALING_SUMMARY.txt"
echo "CHANNEL SCALING - $(date)  ECP5 LFE5U-85F $PACKAGE -$SPEED @ ${FREQ} MHz, ITER_PER_STAGE=$IPS" > "$OUT"
echo "yosys: $(yosys -V)" >> "$OUT"
echo "nextpnr: $(nextpnr-ecp5 --version 2>&1 | head -n 1)" >> "$OUT"

# 1. equivalence check
iverilog -g2012 -o "$WORK/logs/eq" $COMMON "$S/emg_fpga_top.v" "$S/emg_fpga_top_n.v" "$S/scaling_equiv_tb.v"
vvp -n "$WORK/logs/eq" | grep "SCALING EQUIVALENCE" | tee -a "$OUT"

# 2. resources vs channel count (core only, no I/O constraint)
for CH in 4 8 16 32 64; do
  echo "== synth CH=$CH =="
  yosys -q -l "$WORK/logs/synth_${CH}ch.log" -p "
    read_verilog $COMMON $S/emg_fpga_top_n.v;
    chparam -set CH $CH -set ITER_PER_STAGE $IPS emg_fpga_top_n;
    hierarchy -check -top emg_fpga_top_n;
    synth_ecp5 $SYNTH_OPTS -top emg_fpga_top_n;
    tee -o $WORK/results/stat_${CH}ch.txt stat"
  {
    echo; echo "=== SYNTH CH=$CH ==="
    grep -E "LUT4|TRELLIS_FF|MULT18X18D|CCU2C" "$WORK/results/stat_${CH}ch.txt" | tail -n 4
  } >> "$OUT"
done

# 3. full-design place & route (all channels, multiplexed read-out)
for CH in 4 8 16; do
  echo "== P&R full design CH=$CH =="
  yosys -q -l "$WORK/logs/synth_mux_${CH}ch.log" -p "
    read_verilog -sv $COMMON $S/emg_fpga_top_n.v $S/emg_fpga_top_mux.v;
    chparam -set CH $CH -set ITER_PER_STAGE $IPS emg_fpga_top_mux;
    hierarchy -check -top emg_fpga_top_mux;
    synth_ecp5 $SYNTH_OPTS -top emg_fpga_top_mux -json $WORK/results/mux_${CH}ch.json"
  nextpnr-ecp5 --$DEVICE --package $PACKAGE --speed $SPEED \
    --json "$WORK/results/mux_${CH}ch.json" --freq $FREQ \
    --lpf-allow-unconstrained --timing-allow-fail \
    --log "$WORK/logs/pnr_mux_${CH}ch.log" >/dev/null 2>&1 || echo "nextpnr failed (CH=$CH)"
  {
    echo; echo "=== FULL P&R CH=$CH ==="
    grep -E "Max frequency for clock" "$WORK/logs/pnr_mux_${CH}ch.log" | tail -n 1 || echo "no timing line"
    grep -E "ns logic, .* ns routing" "$WORK/logs/pnr_mux_${CH}ch.log" | head -n 1 || true
    sed -n '/Device utilisation/,/^Info: *$/p' "$WORK/logs/pnr_mux_${CH}ch.log" \
      | grep -E "TRELLIS_SLICE|TRELLIS_IO|TRELLIS_FF|MULT18X18D|TRELLIS_COMB" || true
  } >> "$OUT"
done

echo; cat "$OUT"
echo; echo "Send back: $OUT"
