`timescale 1ns / 1ps

// Prefix mask module: Directly mask data to keep only high-order prefix bits
// For valid_len = n, keeps bits [63:64-n] and zeros [64-n-1:0]
// Uses case statement for efficient synthesis
module prefix_mask (
    input [6:0] valid_len,  // Valid length (0-64)
    input [63:0] data,     // Input 64-bit data
    output reg [63:0] data_masked  // Output masked data
);

    always_comb begin
        case (valid_len)
            7'd0:   data_masked = 64'd0;
            7'd1:   data_masked = {data[63], 63'd0};
            7'd2:   data_masked = {data[63:62], 62'd0};
            7'd3:   data_masked = {data[63:61], 61'd0};
            7'd4:   data_masked = {data[63:60], 60'd0};
            7'd5:   data_masked = {data[63:59], 59'd0};
            7'd6:   data_masked = {data[63:58], 58'd0};
            7'd7:   data_masked = {data[63:57], 57'd0};
            7'd8:   data_masked = {data[63:56], 56'd0};
            7'd9:   data_masked = {data[63:55], 55'd0};
            7'd10:  data_masked = {data[63:54], 54'd0};
            7'd11:  data_masked = {data[63:53], 53'd0};
            7'd12:  data_masked = {data[63:52], 52'd0};
            7'd13:  data_masked = {data[63:51], 51'd0};
            7'd14:  data_masked = {data[63:50], 50'd0};
            7'd15:  data_masked = {data[63:49], 49'd0};
            7'd16:  data_masked = {data[63:48], 48'd0};
            7'd17:  data_masked = {data[63:47], 47'd0};
            7'd18:  data_masked = {data[63:46], 46'd0};
            7'd19:  data_masked = {data[63:45], 45'd0};
            7'd20:  data_masked = {data[63:44], 44'd0};
            7'd21:  data_masked = {data[63:43], 43'd0};
            7'd22:  data_masked = {data[63:42], 42'd0};
            7'd23:  data_masked = {data[63:41], 41'd0};
            7'd24:  data_masked = {data[63:40], 40'd0};
            7'd25:  data_masked = {data[63:39], 39'd0};
            7'd26:  data_masked = {data[63:38], 38'd0};
            7'd27:  data_masked = {data[63:37], 37'd0};
            7'd28:  data_masked = {data[63:36], 36'd0};
            7'd29:  data_masked = {data[63:35], 35'd0};
            7'd30:  data_masked = {data[63:34], 34'd0};
            7'd31:  data_masked = {data[63:33], 33'd0};
            7'd32:  data_masked = {data[63:32], 32'd0};
            7'd33:  data_masked = {data[63:31], 31'd0};
            7'd34:  data_masked = {data[63:30], 30'd0};
            7'd35:  data_masked = {data[63:29], 29'd0};
            7'd36:  data_masked = {data[63:28], 28'd0};
            7'd37:  data_masked = {data[63:27], 27'd0};
            7'd38:  data_masked = {data[63:26], 26'd0};
            7'd39:  data_masked = {data[63:25], 25'd0};
            7'd40:  data_masked = {data[63:24], 24'd0};
            7'd41:  data_masked = {data[63:23], 23'd0};
            7'd42:  data_masked = {data[63:22], 22'd0};
            7'd43:  data_masked = {data[63:21], 21'd0};
            7'd44:  data_masked = {data[63:20], 20'd0};
            7'd45:  data_masked = {data[63:19], 19'd0};
            7'd46:  data_masked = {data[63:18], 18'd0};
            7'd47:  data_masked = {data[63:17], 17'd0};
            7'd48:  data_masked = {data[63:16], 16'd0};
            7'd49:  data_masked = {data[63:15], 15'd0};
            7'd50:  data_masked = {data[63:14], 14'd0};
            7'd51:  data_masked = {data[63:13], 13'd0};
            7'd52:  data_masked = {data[63:12], 12'd0};
            7'd53:  data_masked = {data[63:11], 11'd0};
            7'd54:  data_masked = {data[63:10], 10'd0};
            7'd55:  data_masked = {data[63:9], 9'd0};
            7'd56:  data_masked = {data[63:8], 8'd0};
            7'd57:  data_masked = {data[63:7], 7'd0};
            7'd58:  data_masked = {data[63:6], 6'd0};
            7'd59:  data_masked = {data[63:5], 5'd0};
            7'd60:  data_masked = {data[63:4], 4'd0};
            7'd61:  data_masked = {data[63:3], 3'd0};
            7'd62:  data_masked = {data[63:2], 2'd0};
            7'd63:  data_masked = {data[63:1], 1'd0};
            7'd64:  data_masked = data;
            default: data_masked = 64'd0;
        endcase
    end

endmodule

