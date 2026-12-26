#!/usr/bin/env bash
# Time-shared design: verify against the 677,376 checked values (plain ZC) and the dead-band ZC run,
# then resources for feature sets; plus the parallel SSC module cost. Also checks SSC RTL vs a model.
source "$HOME/oss-cad-suite/environment"
B="$(cd "$(dirname "$0")" && pwd)"; W="$HOME/timeshared"; mkdir -p "$W"; cd "$W"
cp "$B"/*.v .; cp "$B/../real_emg_check/work/emg.hex" .; sed -i 's/\r$//' *.v
O=TS_RESULTS.txt; : > $O
for db in 0 1; do
  iverilog -g2012 -DZCDB=$db -o ts$db ts_feat.v ts_tb.v && vvp -n ts$db | grep TS | sed "s/^/ZC_DB=$db /" >> $O; cp ts_features.csv "$B/ts_features_db$db.csv"
done
# SSC parallel module: dump for model check
cat > ssc_tb.v <<'EOF'
`timescale 1ns/1ps
module ssc_tb; reg clk=0,rst=1,v=0; reg [127:0] x=0; always #5 clk=~clk; wire [39:0] s; wire fv;
ssc8 dut(.clk(clk),.rst(rst),.valid_in(v),.emg_in(x),.ssc_features(s),.feature_valid(fv));
integer fi,fo,r,c,n=0; reg [127:0] w;
initial begin fi=$fopen("emg.hex","r"); fo=$fopen("ssc.csv","w"); #12 rst=0; r=$fscanf(fi,"%h\n",w);
 while(r==1) begin @(negedge clk); v=1; x=w; r=$fscanf(fi,"%h\n",w); end @(negedge clk); v=0; repeat(20) @(posedge clk); $display("SSC vectors: %0d",n); $fclose(fo); $finish; end
always @(posedge clk) begin #1; if(fv) begin n=n+1; for(c=0;c<8;c=c+1) $fdisplay(fo,"%0d",s[c*5+:5]); end end
endmodule
EOF
iverilog -g2012 -o sscsim ssc.v ssc_tb.v && vvp -n sscsim | grep SSC >> $O; cp ssc.csv "$B/ssc_rtl.csv"
syn() { yosys -q -p "read_verilog -sv $2; $3 hierarchy -check -top $4; synth_ecp5 -nodffe -nowidelut -dff -top $4; tee -o $1.stat stat" > $1.log 2>&1 || echo "$1 SYNTH FAILED" >> $O
        echo "$1: $(grep -E 'LUT4|TRELLIS_FF|MULT18X18D|CCU2C|DPR16X4|DP16KD' $1.stat | tail -6 | tr -s ' ' | tr '\n' ';')" >> $O; }
for p in "TS_MAV:1:0:0:0:0" "TS_RMS:0:1:0:0:0" "TS_WL:0:0:1:0:0" "TS_ZCdb:0:0:0:1:1" "TS_MAV_WL:1:0:1:0:0" "TS_ALL:1:1:1:1:0" "TS_ALLdb:1:1:1:1:1"; do
  IFS=: read n a b c d e <<< "$p"; syn $n ts_feat.v "chparam -set EN_MAV $a -set EN_RMS $b -set EN_WL $c -set EN_ZC $d -set ZC_DB $e ts_feat;" ts_feat
done
syn SSC8_parallel ssc.v "" ssc8
echo DONE >> $O; cp $O "$B/"; cat $O
