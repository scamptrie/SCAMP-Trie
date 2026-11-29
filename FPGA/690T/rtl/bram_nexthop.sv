`timescale 1ns / 1ps

// BRAM module for storing nexthop values
// Used in nexthop lookup to lookup final nexthop value
module bram_nexthop #(
    parameter ADDR_WIDTH = 22,  // Address width (22 bits for nexthopPointer)
    parameter DATA_WIDTH = 8,   // Data width (8 bits for nexthop value)
    parameter DEPTH = 300000   // Memory depth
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
