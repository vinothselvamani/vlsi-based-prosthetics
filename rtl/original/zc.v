module zc (
    input wire clk,
    input wire rst,
    input wire valid_in,
    input wire signed [15:0] emg_in,

    output reg [4:0] zc_out,
    output reg valid_out
);

reg signed [15:0] previous_sample;
reg [3:0] count;
reg [4:0] zc_count;

wire sign_change;

assign sign_change =
    previous_sample[15] != emg_in[15];

always @(posedge clk or posedge rst) begin

    if (rst) begin
        previous_sample <= 0;
        count <= 0;
        zc_count <= 0;
        zc_out <= 0;
        valid_out <= 0;
    end

    else begin
        valid_out <= 0;

        if (valid_in) begin

            previous_sample <= emg_in;

            if (count == 0) begin
                zc_count <= 0;
                count <= 1;
            end

            else if (count == 15) begin
                zc_out <= zc_count + sign_change;
                zc_count <= 0;
                count <= 0;
                valid_out <= 1;
            end

            else begin
                zc_count <= zc_count + sign_change;
                count <= count + 1;
            end
        end
    end
end

endmodule
