#!/usr/bin/env bash
# Hardware cost of every feature combination: 8-channel core resources + P&R (3 seeds, 95 MHz).
source "$HOME/oss-cad-suite/environment"
B="$(cd "$(dirname "$0")" && pwd)"; W="$HOME/feature_cost"; mkdir -p "$W/t"; cd "$W"
cp "$HOME"/design_d/{mav,wl,zc,rms_d,top_mux_generic,real_d_tb}.v "$HOME"/reviewer_e/rms_e.v "$B"/feat_top.v .; cp "$B/../real_emg_check/work/emg.hex" .; sed -i 's/\r$//' *.v
export O=FEATURE_COST.txt; : > $O
# functional check: all four and all-four-with-dead-band, on the 21,168 stored windows
for db in 0 1; do
  sed "s/emg_fpga_top_d dut/feat_top #(.ZC_DB($db)) dut/" real_d_tb.v > tb$db.v
  iverilog -g2012 -o s$db mav.v wl.v zc.v rms_d.v feat_top.v tb$db.v && vvp -n s$db > /dev/null; cp rtl_features.csv rtl_db$db.csv
done
cmp rtl_db0.csv "$B/../real_emg_check/work/rtl_features.csv" && echo "feat_top all-four identical to 677,376 verified values" >> $O || echo "feat_top DIFFERS" >> $O
cp rtl_db1.csv "$B/rtl_db1.csv"
P=""
add() { P="$P $1:$2:$3:$4:$5:$6:$7"; }   # name MAV RMS WL ZC DB rmsmod
add MAV 1 0 0 0 0 rms_d; add RMS 0 1 0 0 0 rms_d; add RMSseq 0 1 0 0 0 rms_e; add WL 0 0 1 0 0 rms_d; add ZC 0 0 0 1 0 rms_d; add ZCdb 0 0 0 1 1 rms_d
add MAV_WL 1 0 1 0 0 rms_d; add MAV_ZCdb 1 0 0 1 1 rms_d; add MAV_WL_ZCdb 1 0 1 1 1 rms_d; add RMS_WL 0 1 1 0 0 rms_d
add MAV_RMS 1 1 0 0 0 rms_d; add ALL 1 1 1 1 0 rms_d; add ALLdb 1 1 1 1 1 rms_d; add ALLseq 1 1 1 1 0 rms_e
for p in $P; do IFS=: read n a b c d e m <<< "$p"
  yosys -q -p "read_verilog -sv -DRMS_MOD=$m mav.v wl.v zc.v $m.v feat_top.v; chparam -set EN_MAV $a -set EN_RMS $b -set EN_WL $c -set EN_ZC $d -set ZC_DB $e feat_top; hierarchy -check -top feat_top; synth_ecp5 -nodffe -nowidelut -dff -top feat_top; tee -o t/$n.stat stat" > t/$n.core.log 2>&1 || echo "$n CORE SYNTH FAILED" >> $O
  echo "$n core: $(grep -E 'LUT4|TRELLIS_FF|MULT18X18D|CCU2C' t/$n.stat | tail -4 | tr -s ' ' | tr '\n' ';')" >> $O
  sed "s/CH = 8, parameter EN_MAV = 1, parameter EN_RMS = 1, parameter EN_WL = 1, parameter EN_ZC = 1, parameter ZC_DB = 0/CH = 8, parameter EN_MAV = $a, parameter EN_RMS = $b, parameter EN_WL = $c, parameter EN_ZC = $d, parameter ZC_DB = $e/" feat_top.v > f_$n.v
  yosys -q -p "read_verilog -sv -DCORE=feat_top -DINPUT_REG_IN_CORE -DRMS_MOD=$m mav.v wl.v zc.v $m.v f_$n.v top_mux_generic.v; hierarchy -check -top top_mux_generic; synth_ecp5 -nodffe -nowidelut -dff -top top_mux_generic -json t/$n.json" > t/$n.syn.log 2>&1 || echo "$n P&R SYNTH FAILED" >> $O
done
par() { timeout 600 nextpnr-ecp5 --85k --package CABGA381 --speed 6 --json t/$1.json --freq 95 --seed $2 --lpf-allow-unconstrained --timing-allow-fail --log t/$1.$2.log >/dev/null 2>&1; echo "$1 seed $2 exit $? | $(grep 'Max frequency for clock' t/$1.$2.log | tail -1 | sed 's/.*: //')" >> $O; }
export -f par
for p in $P; do for s in 21 22 23; do echo "${p%%:*} $s"; done; done | xargs -P 4 -L 1 bash -c 'par $0 $1'
echo DONE >> $O; cp $O "$B/../results/"; cat $O
