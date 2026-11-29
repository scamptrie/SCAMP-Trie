`timescale 1ns / 1ps

// Low bitmask module: Mask data to keep only low position bits
// For position = n, keeps bits [n-1:0] and zeros [63:n]
// Uses case statement for efficient synthesis
module bitmask_low (
    input [5:0] position,  // Position (0-64), keep bits [position-1:0]
    input [63:0] data,     // Input 64-bit data
    output reg [63:0] data_masked  // Output masked data (low position bits only)
);

    always_comb begin
        case (position)
            6'd0:   data_masked = 64'd0;
            6'd1:   data_masked = {63'd0, data[0]};
            6'd2:   data_masked = {62'd0, data[1:0]};
            6'd3:   data_masked = {61'd0, data[2:0]};
            6'd4:   data_masked = {60'd0, data[3:0]};
            6'd5:   data_masked = {59'd0, data[4:0]};
            6'd6:   data_masked = {58'd0, data[5:0]};
            6'd7:   data_masked = {57'd0, data[6:0]};
            6'd8:   data_masked = {56'd0, data[7:0]};
            6'd9:   data_masked = {55'd0, data[8:0]};
            6'd10:  data_masked = {54'd0, data[9:0]};
            6'd11:  data_masked = {53'd0, data[10:0]};
            6'd12:  data_masked = {52'd0, data[11:0]};
            6'd13:  data_masked = {51'd0, data[12:0]};
            6'd14:  data_masked = {50'd0, data[13:0]};
            6'd15:  data_masked = {49'd0, data[14:0]};
            6'd16:  data_masked = {48'd0, data[15:0]};
            6'd17:  data_masked = {47'd0, data[16:0]};
            6'd18:  data_masked = {46'd0, data[17:0]};
            6'd19:  data_masked = {45'd0, data[18:0]};
            6'd20:  data_masked = {44'd0, data[19:0]};
            6'd21:  data_masked = {43'd0, data[20:0]};
            6'd22:  data_masked = {42'd0, data[21:0]};
            6'd23:  data_masked = {41'd0, data[22:0]};
            6'd24:  data_masked = {40'd0, data[23:0]};
            6'd25:  data_masked = {39'd0, data[24:0]};
            6'd26:  data_masked = {38'd0, data[25:0]};
            6'd27:  data_masked = {37'd0, data[26:0]};
            6'd28:  data_masked = {36'd0, data[27:0]};
            6'd29:  data_masked = {35'd0, data[28:0]};
            6'd30:  data_masked = {34'd0, data[29:0]};
            6'd31:  data_masked = {33'd0, data[30:0]};
            6'd32:  data_masked = {32'd0, data[31:0]};
            6'd33:  data_masked = {31'd0, data[32:0]};
            6'd34:  data_masked = {30'd0, data[33:0]};
            6'd35:  data_masked = {29'd0, data[34:0]};
            6'd36:  data_masked = {28'd0, data[35:0]};
            6'd37:  data_masked = {27'd0, data[36:0]};
            6'd38:  data_masked = {26'd0, data[37:0]};
            6'd39:  data_masked = {25'd0, data[38:0]};
            6'd40:  data_masked = {24'd0, data[39:0]};
            6'd41:  data_masked = {23'd0, data[40:0]};
            6'd42:  data_masked = {22'd0, data[41:0]};
            6'd43:  data_masked = {21'd0, data[42:0]};
            6'd44:  data_masked = {20'd0, data[43:0]};
            6'd45:  data_masked = {19'd0, data[44:0]};
            6'd46:  data_masked = {18'd0, data[45:0]};
            6'd47:  data_masked = {17'd0, data[46:0]};
            6'd48:  data_masked = {16'd0, data[47:0]};
            6'd49:  data_masked = {15'd0, data[48:0]};
            6'd50:  data_masked = {14'd0, data[49:0]};
            6'd51:  data_masked = {13'd0, data[50:0]};
            6'd52:  data_masked = {12'd0, data[51:0]};
            6'd53:  data_masked = {11'd0, data[52:0]};
            6'd54:  data_masked = {10'd0, data[53:0]};
            6'd55:  data_masked = {9'd0, data[54:0]};
            6'd56:  data_masked = {8'd0, data[55:0]};
            6'd57:  data_masked = {7'd0, data[56:0]};
            6'd58:  data_masked = {6'd0, data[57:0]};
            6'd59:  data_masked = {5'd0, data[58:0]};
            6'd60:  data_masked = {4'd0, data[59:0]};
            6'd61:  data_masked = {3'd0, data[60:0]};
            6'd62:  data_masked = {2'd0, data[61:0]};
            6'd63:  data_masked = {1'd0, data[62:0]};
            default: data_masked = 64'd0;
        endcase
    end

endmodule

