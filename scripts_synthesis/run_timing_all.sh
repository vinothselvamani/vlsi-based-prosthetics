#!/usr/bin/env bash
# Same wrapper, same options, seeds 1-10 (8-channel D) or 1-5 for designs A-D.
source "$HOME/oss-cad-suite/environment"
B="$(cd "$(dirname "$0")" && pwd)"; W="$HOME/design_d"; cd "$W"; mkdir -p t; O=TIMING_ALL.txt; : > $O
syn() { # name CH core rms extra_defines extra_params
  yosys -q -p "read_verilog -sv -DCORE=$3 $5 mav.v wl.v zc.v $4 top_mux_generic.v; chparam -set CH $2 top_mux_generic; $6 hierarchy -check -top top_mux_generic; synth_ecp5 -nodffe -nowidelut -dff -top top_mux_generic -json t/$1.json; tee -o t/$1.stat stat" > t/$1.syn.log 2>&1 || echo "SYNTH FAILED $1" >> $O
}
par() { # name seed
  timeout 1500 nextpnr-ecp5 --85k --package CABGA381 --speed 6 --json t/$1.json --freq 100 --seed $2 --lpf-allow-unconstrained --timing-allow-fail --log t/$1.$2.log >/dev/null 2>&1
  echo "$1 seed $2 exit $? | $(grep 'Max frequency for clock' t/$1.$2.log | tail -1 | sed 's/.*: //')" >> $O
}
export -f par; export O
syn A1 1 core_ab "rms_a.v core_ab.v" "" ""
syn B1 1 core_ab "rms_b.v core_ab.v" "" ""
syn B8 8 core_ab "rms_b.v core_ab.v" "" ""
syn C1 1 core_c "rms_c.v core_c.v" "" ""
syn C8 8 core_c "rms_c.v core_c.v" "" ""
for I in 8 4 2; do
  sed "s/parameter ITER_PER_STAGE = 2/parameter ITER_PER_STAGE = $I/" emg_fpga_top_d.v > d_i$I.v
  syn D8_i$I 8 emg_fpga_top_d "rms_d.v d_i$I.v" "-DINPUT_REG_IN_CORE" ""
done
syn D1 1 emg_fpga_top_d "rms_d.v emg_fpga_top_d.v" "-DINPUT_REG_IN_CORE" ""
for n in A1 B1 B8 C1 C8 D1 D8_i8 D8_i4 D8_i2; do echo "$n cells: $(grep -E 'LUT4|TRELLIS_FF|MULT18X18D|CCU2C' t/$n.stat | tail -4 | tr -s ' ' | tr '\n' ';')" >> $O; done
{ for n in A1 B1 B8 C1 C8 D1 D8_i8 D8_i4; do for s in 1 2 3 4 5; do echo "$n $s"; done; done; for s in $(seq 1 10); do echo "D8_i2 $s"; done; } | xargs -P 4 -L 1 bash -c 'par $0 $1'
for n in C8 D8_i2 D1; do echo "$n seed 1 worst path: $(sed -n '/Critical path report for clock/,/ns logic/p' t/$n.1.log | grep -E 'Source|Sink' | sed -n '1p;$p' | sed 's/.*\(Source\|Sink\)/\1/' | cut -c1-90 | tr '\n' ' ')" >> $O; sed -n '/Device utilisation/,/^Info: *$/p' t/$n.1.log | grep -E 'TRELLIS_COMB|TRELLIS_FF|MULT18X18D|TRELLIS_IO' | sed "s/^/$n /" >> $O; done
echo DONE >> $O; cp $O "$B/results/"; cat $O
