module wl (
    input wire clk,
    input wire rst,
    input wire valid_in,
    input wire signed [15:0] emg_in,

    output reg [19:0] wl_out,
    output reg valid_out
);

reg signed [15:0] previous_sample;
reg [19:0] wl_sum;
reg [3:0] count;

wire signed [16:0] difference;
wire [16:0] abs_difference;

assign difference =
    {emg_in[15], emg_in} -
    {previous_sample[15], previous_sample};

assign abs_difference =
    difference[16] ? -difference : difference;

always @(posedge clk or posedge rst) begin

    if (rst) begin
        previous_sample <= 0;
        wl_sum <= 0;
        count <= 0;
        wl_out <= 0;
        valid_out <= 0;
    end

    else begin
        valid_out <= 0;

        if (valid_in) begin

            previous_sample <= emg_in;

            if (count == 0) begin
                wl_sum <= 0;
                count <= 1;
            end

            else if (count == 15) begin
                wl_out <= wl_sum + abs_difference;
                wl_sum <= 0;
                count <= 0;
                valid_out <= 1;
            end

            else begin
                wl_sum <= wl_sum + abs_difference;
                count <= count + 1;
            end

        end
    end
end

endmodule
