`timescale 1ns / 1ps

// BRAM module for storing nexthop bitmap
// Used in nexthop lookup to lookup nexthop bitmap
module bram_nh_bitmap #(
    parameter ADDR_WIDTH = 16,  // Address width (16 bits for nexthopBitmapPointer)
    parameter DATA_WIDTH = 64,  // Bitmap width (64 bits)
    parameter DEPTH = 65536  // Memory depth (can be manually set, default 2^16)
)(
    input clk,
    input [ADDR_WIDTH-1:0] addr,
    output reg [DATA_WIDTH-1:0] dout
);

    (* ram_style = "block" *) reg [DATA_WIDTH-1:0] mem [0:DEPTH-1];
    
    always_ff @(posedge clk) begin
        dout <= mem[addr];
    end
    
    // Initialize memory
    initial begin
        for (int i = 0; i < DEPTH; i++) begin
            mem[i] = 0;
        end
    end

endmodule

