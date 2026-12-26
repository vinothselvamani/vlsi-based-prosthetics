// =====================================================================
// RMS feature - design D: registered square + pipelined integer square root
// (generated from pipelined_rtl/rms.v by make_variants.py; one extra cycle)
//
// Same ports and same numerical results as the original rms.v.
// The 16-iteration square root is split into SQRT_STAGES register
// stages (ITER_PER_STAGE iterations each), plus one input register,
// so rms_out / valid_out appear SQRT_STAGES + 1 clock cycles later than
// in the original design (RMS_LATENCY below).
// Requirement: ITER_PER_STAGE >= 2, so RMS_LATENCY < 16 (the result
// leaves the pipeline before the next window can complete).
// =====================================================================
module rms_d #(
    parameter ITER_PER_STAGE = 2,                 // 1, 2, 4, 8 or 16
    parameter SQRT_STAGES    = 16 / ITER_PER_STAGE
) (
    input wire clk,
    input wire rst,
    input wire valid_in,
    input wire signed [15:0] emg_in,

    output reg [15:0] rms_out,
    output reg valid_out
);

reg [35:0] sum_sq;
reg [3:0] count;

reg  signed [31:0] square;      // registered product
reg                valid_r;     // valid_in delayed with it
wire [35:0] total_sq;

always @(posedge clk or posedge rst) begin
    if (rst) begin square <= 0; valid_r <= 0; end
    else     begin square <= emg_in * emg_in; valid_r <= valid_in; end
end
assign total_sq = sum_sq + {4'b0000, square};

// ---------------- window accumulation (unchanged) --------------------
reg        start;          // pulses when a window completes
reg [31:0] start_value;    // mean square of that window

always @(posedge clk or posedge rst) begin
    if (rst) begin
        sum_sq <= 0;
        count <= 0;
        start <= 0;
        start_value <= 0;
    end
    else begin
        start <= 0;
        if (valid_r) begin
            if (count == 15) begin
                start_value <= total_sq >> 4;
                start <= 1;
                sum_sq <= 0;
                count <= 0;
            end
            else begin
                sum_sq <= total_sq;
                count <= count + 1;
            end
        end
    end
end

// ---------------- pipelined digit-by-digit square root --------------
// One iteration k (0..15) uses bit = 1 << (30 - 2k).
function [63:0] sqrt_step;               // returns {num, res}
    input [31:0] num_in;
    input [31:0] res_in;
    input integer k;
    reg [31:0] bitv;
    begin
        bitv = 32'd1 << (30 - 2 * k);
        if (num_in >= res_in + bitv)
            sqrt_step = {num_in - (res_in + bitv), (res_in >> 1) + bitv};
        else
            sqrt_step = {num_in, res_in >> 1};
    end
endfunction

reg [31:0] p_num [0:SQRT_STAGES-1];
reg [31:0] p_res [0:SQRT_STAGES-1];
reg        p_v   [0:SQRT_STAGES-1];

integer s, j;
reg [31:0] n_tmp, r_tmp;
reg [63:0] step;

always @(posedge clk or posedge rst) begin
    if (rst) begin
        for (s = 0; s < SQRT_STAGES; s = s + 1) begin
            p_num[s] <= 0;
            p_res[s] <= 0;
            p_v[s]   <= 0;
        end
        rms_out   <= 0;
        valid_out <= 0;
    end
    else begin
        for (s = 0; s < SQRT_STAGES; s = s + 1) begin
            if (s == 0) begin
                n_tmp = start_value;
                r_tmp = 32'd0;
            end
            else begin
                n_tmp = p_num[s-1];
                r_tmp = p_res[s-1];
            end
            for (j = 0; j < ITER_PER_STAGE; j = j + 1) begin
                step  = sqrt_step(n_tmp, r_tmp, s * ITER_PER_STAGE + j);
                n_tmp = step[63:32];
                r_tmp = step[31:0];
            end
            p_num[s] <= n_tmp;
            p_res[s] <= r_tmp;
            p_v[s]   <= (s == 0) ? start : p_v[s-1];
        end

        // final stage result -> registered output (held until next window)
        valid_out <= p_v[SQRT_STAGES-1];
        if (p_v[SQRT_STAGES-1])
            rms_out <= p_res[SQRT_STAGES-1][15:0];
    end
end

endmodule
