#!/usr/bin/env bash
source "$HOME/oss-cad-suite/environment"; B="$(cd "$(dirname "$0")" && pwd)"; cd "$HOME/timeshared"; cp "$B/ts_feat.v" .; sed -i 's/\r$//' ts_feat.v
O=TS_RESULTS2.txt; : > $O
for db in 0 1; do iverilog -g2012 -DZCDB=$db -o ts$db ts_feat.v ts_tb.v && vvp -n ts$db | grep TS | sed "s/^/ZC_DB=$db /" >> $O; cp ts_features.csv "$B/ts_features_db$db.csv"; done
syn() { yosys -q -p "read_verilog -sv ts_feat.v; chparam $2 ts_feat; hierarchy -check -top ts_feat; synth_ecp5 -nodffe -nowidelut -dff -top ts_feat -json $1.json; tee -o $1.stat stat" > $1.log 2>&1 || echo "$1 SYNTH FAILED" >> $O
        echo "$1: $(grep -E 'LUT4|TRELLIS_FF|MULT18X18D|CCU2C|DPR16X4' $1.stat | tail -6 | tr -s ' ' | tr '\n' ';')" >> $O; }
syn TS_MAV "-set EN_MAV 1 -set EN_RMS 0 -set EN_WL 0 -set EN_ZC 0"
syn TS_RMS "-set EN_MAV 0 -set EN_RMS 1 -set EN_WL 0 -set EN_ZC 0"
syn TS_WL "-set EN_MAV 0 -set EN_RMS 0 -set EN_WL 1 -set EN_ZC 0"
syn TS_ZCdb "-set EN_MAV 0 -set EN_RMS 0 -set EN_WL 0 -set EN_ZC 1 -set ZC_DB 1"
syn TS_MAV_WL "-set EN_MAV 1 -set EN_RMS 0 -set EN_WL 1 -set EN_ZC 0"
syn TS_MAV_ZCdb "-set EN_MAV 1 -set EN_RMS 0 -set EN_WL 0 -set EN_ZC 1 -set ZC_DB 1"
syn TS_ALL "-set EN_MAV 1 -set EN_RMS 1 -set EN_WL 1 -set EN_ZC 1"
syn TS_ALLdb "-set EN_MAV 1 -set EN_RMS 1 -set EN_WL 1 -set EN_ZC 1 -set ZC_DB 1"
for n in TS_MAV TS_ALL; do timeout 600 nextpnr-ecp5 --85k --package CABGA381 --speed 6 --json $n.json --freq 20 --lpf-allow-unconstrained --timing-allow-fail --log $n.pnr.log >/dev/null 2>&1; echo "$n P&R exit $? | $(grep 'Max frequency for clock' $n.pnr.log | tail -1 | sed 's/.*: //')" >> $O; done
echo DONE >> $O; cp $O "$B/"; cat $O