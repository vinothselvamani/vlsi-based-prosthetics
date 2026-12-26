#!/usr/bin/env bash
# Confirmation of the 95 MHz target: design D, 8 channels, NEW seeds 11-20, constraint 95 MHz.
source "$HOME/oss-cad-suite/environment"
B="$(cd "$(dirname "$0")" && pwd)"; cd "$HOME/design_d"; mkdir -p t95; export O=TIMING_95.txt; : > $O
par() {
  timeout 1500 nextpnr-ecp5 --85k --package CABGA381 --speed 6 --json t/D8_i2.json --freq 95 --seed $1 --lpf-allow-unconstrained --timing-allow-fail --log t95/$1.log >/dev/null 2>&1
  echo "D8_95 seed $1 exit $? | $(grep 'Max frequency for clock' t95/$1.log | tail -1 | sed 's/.*: //')" >> $O
}
export -f par
seq 11 20 | xargs -P 4 -I{} bash -c 'par {}'
echo DONE >> $O; cp $O "$B/results/"; cat $O
