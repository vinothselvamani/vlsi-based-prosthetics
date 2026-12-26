// Slope sign changes with a dead band (parallel, one channel): counts n where the slopes
// (x[n]-x[n-1]) and (x[n+1]-x[n]) have opposite signs and both have magnitude >= TH.
// Same window convention as zc.v/wl.v (no comparison across window boundaries).
module ssc #(parameter TH = 2048) (input wire clk, input wire rst, input wire valid_in, input wire signed [15:0] emg_in,
                                   output reg [4:0] ssc_out, output reg valid_out);
reg signed [15:0] p1; reg signed [16:0] d1; reg [3:0] count; reg [4:0] n;
wire signed [16:0] d2 = {emg_in[15], emg_in} - {p1[15], p1};
wire big1 = (d1[16] ? -d1 : d1) >= TH, big2 = (d2[16] ? -d2 : d2) >= TH;
wire hit = (count >= 2) && big1 && big2 && (d1[16] != d2[16]) && d1 != 0 && d2 != 0;
always @(posedge clk or posedge rst)
    if (rst) begin p1 <= 0; d1 <= 0; count <= 0; n <= 0; ssc_out <= 0; valid_out <= 0; end
    else begin
        valid_out <= 0;
        if (valid_in) begin
            p1 <= emg_in; d1 <= d2;
            if (count == 0) begin n <= 0; count <= 1; end
            else if (count == 15) begin ssc_out <= n + hit; n <= 0; count <= 0; valid_out <= 1; end
            else begin n <= n + hit; count <= count + 1; end
        end
    end
endmodule

module ssc8 #(parameter TH = 2048) (input wire clk, input wire rst, input wire valid_in, input wire [127:0] emg_in,
                                    output wire [39:0] ssc_features, output wire feature_valid);
reg v; reg [127:0] x; always @(posedge clk or posedge rst) if (rst) begin v <= 0; x <= 0; end else begin v <= valid_in; x <= emg_in; end
wire [7:0] vv; genvar c;
generate for (c = 0; c < 8; c = c + 1) begin : C
    ssc #(.TH(TH)) u (.clk(clk), .rst(rst), .valid_in(v), .emg_in(x[c*16 +: 16]), .ssc_out(ssc_features[c*5 +: 5]), .valid_out(vv[c]));
end endgenerate
assign feature_valid = &vv;
endmodule
