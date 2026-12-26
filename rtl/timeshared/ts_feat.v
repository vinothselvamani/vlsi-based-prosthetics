// =====================================================================
// Time-shared eight-channel feature extractor (rate-matched design).
// Samples arrive one channel at a time, ch = 0..7 in order, at most one per
// clock cycle. One adder/multiplier/square-root datapath serves all channels;
// per-channel state is held in small memories. Windows of 16 samples.
// Results match the parallel design (same integer arithmetic).
// One square-root engine (2 iterations per cycle) handles the 8 channels
// after each window, so a window needs at least 8*9 = 72 cycles of sqrt time;
// with one sample per cycle a window lasts 128 cycles.
// =====================================================================
module ts_feat #(parameter EN_MAV = 1, parameter EN_RMS = 1, parameter EN_WL = 1, parameter EN_ZC = 1,
                 parameter ZC_DB = 0, parameter TH = 2048) (
    input  wire clk, input wire rst, input wire valid_in, input wire [2:0] ch, input wire signed [15:0] x,
    output reg [8*16-1:0] mav_o, output reg [8*16-1:0] rms_o, output reg [8*20-1:0] wl_o, output reg [8*5-1:0] zc_o,
    output reg fv);

reg [3:0] cnt;                                   // sample index in the window (shared by all channels)
reg [19:0] acc_a [0:7]; reg [35:0] acc_s [0:7]; reg [15:0] prv [0:7]; reg [19:0] acc_w [0:7]; reg [4:0] acc_z [0:7];
wire first = (cnt == 4'd0), last = (cnt == 4'd15);
wire [15:0] ax = x[15] ? -x : x;
wire signed [31:0] sq = x * x;
wire signed [15:0] pv = prv[ch];
wire signed [16:0] df = {x[15], x} - {pv[15], pv};
wire [16:0] adf = df[16] ? -df : df;
wire hit = (pv[15] != x[15]) && (!ZC_DB || adf >= TH);
wire [19:0] na = first ? {4'd0, ax} : acc_a[ch] + ax;
wire [35:0] ns = first ? {4'd0, sq} : acc_s[ch] + {4'd0, sq};
wire [19:0] nw = first ? 20'd0 : acc_w[ch] + adf;
wire [4:0]  nz = first ? 5'd0 : acc_z[ch] + hit;
wire [7:0] ch20 = {ch, 4'b0} + {ch, 2'b0};   // ch*20 by shifts (avoids an inferred multiplier)
wire [5:0] ch5 = {ch, 2'b0} + ch;

reg [31:0] msq [0:7]; reg [7:0] pend;
reg busy; reg [2:0] cur; reg [3:0] it; reg [31:0] num, res, bitv; reg [3:0] done;
reg [31:0] n_t, r_t, b_t; integer j;
always @* begin
    n_t = num; r_t = res; b_t = bitv;
    for (j = 0; j < 2; j = j + 1) begin
        if (n_t >= r_t + b_t) begin n_t = n_t - (r_t + b_t); r_t = (r_t >> 1) + b_t; end
        else r_t = r_t >> 1;
        b_t = b_t >> 2;
    end
end
// lowest pending channel
reg [2:0] nxt; reg any; integer k;
always @* begin nxt = 0; any = 0; for (k = 7; k >= 0; k = k - 1) if (pend[k]) begin nxt = k; any = 1; end end

always @(posedge clk) begin                      // per-channel state memories (one write per cycle)
    if (valid_in) begin
        if (EN_MAV) acc_a[ch] <= na;
        if (EN_RMS) acc_s[ch] <= ns;
        if (EN_WL || EN_ZC) prv[ch] <= x;
        if (EN_WL) acc_w[ch] <= nw;
        if (EN_ZC) acc_z[ch] <= nz;
        if (EN_RMS && last) msq[ch] <= ns[35:4];
    end
end

always @(posedge clk or posedge rst) begin
    if (rst) begin
        cnt <= 0; pend <= 0; busy <= 0; cur <= 0; it <= 0; num <= 0; res <= 0; bitv <= 0; done <= 0; fv <= 0;
        mav_o <= 0; rms_o <= 0; wl_o <= 0; zc_o <= 0;
    end else begin
        fv <= 0;
        if (valid_in) begin
            if (ch == 3'd7) cnt <= cnt + 1'b1;
            if (last) begin
                if (EN_MAV) mav_o[ch*16 +: 16] <= na[19:4];
                if (EN_WL)  wl_o[ch20 +: 20] <= nw;
                if (EN_ZC)  zc_o[ch5 +: 5]   <= nz;
                if (EN_RMS) pend[ch] <= 1'b1;
                else if (ch == 3'd7) fv <= 1'b1;
            end
        end
        if (EN_RMS) begin
            if (!busy && any) begin
                busy <= 1; cur <= nxt; it <= 0; num <= msq[nxt]; res <= 0; bitv <= 32'h40000000;
                pend[nxt] <= 1'b0;
                if (valid_in && last) pend[ch] <= 1'b1;   // keep a request arriving in the same cycle
            end else if (busy) begin
                num <= n_t; res <= r_t; bitv <= b_t; it <= it + 1'b1;
                if (it == 4'd7) begin
                    busy <= 0; rms_o[cur*16 +: 16] <= r_t[15:0];
                    if (done == 4'd7) begin done <= 0; fv <= 1'b1; end else done <= done + 1'b1;
                end
            end
        end
    end
end
endmodule
