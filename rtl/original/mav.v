module mav (
    input wire clk,
    input wire rst,
    input wire valid_in,
    input wire signed [15:0] emg_in,

    output reg [15:0] mav_out,
    output reg valid_out
);

reg [19:0] sum;
reg [3:0] count;

wire [15:0] abs_emg;

assign abs_emg = emg_in[15] ? -emg_in : emg_in;

always @(posedge clk or posedge rst) begin
    if (rst) begin
        sum <= 0;
        count <= 0;
        mav_out <= 0;
        valid_out <= 0;
    end
    else begin
        valid_out <= 0;

        if (valid_in) begin
            if (count == 15) begin
                mav_out <= (sum + abs_emg) >> 4;
                sum <= 0;
                count <= 0;
                valid_out <= 1;
            end
            else begin
                sum <= sum + abs_emg;
                count <= count + 1;
            end
        end
    end
end

endmodule
