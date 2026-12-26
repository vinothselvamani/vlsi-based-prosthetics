module rms (
    input wire clk,
    input wire rst,
    input wire valid_in,
    input wire signed [15:0] emg_in,

    output reg [15:0] rms_out,
    output reg valid_out
);

reg [35:0] sum_sq;
reg [3:0] count;

wire signed [31:0] square;
wire [35:0] total_sq;

assign square = emg_in * emg_in;
assign total_sq = sum_sq + {4'b0000, square};

// Integer square-root function
function [15:0] isqrt;
    input [31:0] value;
    reg [31:0] root;
    reg [31:0] trial;
    integer i;

    begin
        root = 0;

        for (i = 15; i >= 0; i = i - 1) begin
            trial = root | (32'd1 << i);

            if (({32'b0, trial} * trial) <= {32'b0, value})
                root = trial;
        end

        isqrt = root[15:0];
    end
endfunction

always @(posedge clk or posedge rst) begin

    if (rst) begin
        sum_sq <= 0;
        count <= 0;
        rms_out <= 0;
        valid_out <= 0;
    end

    else begin
        valid_out <= 0;

        if (valid_in) begin

            if (count == 15) begin
                rms_out <= isqrt(total_sq >> 4);

                sum_sq <= 0;
                count <= 0;
                valid_out <= 1;
            end

            else begin
                sum_sq <= total_sq;
                count <= count + 1;
            end
        end
    end
end

endmodule
