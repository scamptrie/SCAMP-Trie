`timescale 1ns / 1ps

// BRAM module for hash tables
// Each entry: 1 bit hit flag + 22 bit address + 4 bit stageID = 27 bits
module bram_hash #(
    parameter ADDR_WIDTH = 12,  // Address width (12 bits for 2^12 entries)
    parameter DATA_WIDTH = 27,  // Data width (1 bit hit + 22 bit addr + 4 bit stageID)
    parameter DEPTH = 4096  // Memory depth (can be manually set, default 2^12)
)(
    input clk,
    input [ADDR_WIDTH-1:0] addr,
    output reg [DATA_WIDTH-1:0] dout
);

    // Memory: [hit(1), addr(22), stageID(4)]
    (* ram_style = "block" *) reg [DATA_WIDTH-1:0] mem [0:DEPTH-1];
    
    always_ff @(posedge clk) begin
        dout <= mem[addr];
    end
    
    // Initialize memory
    initial begin
        for (int i = 0; i < DEPTH; i++) begin
            mem[i] = 0;  // All entries initially invalid
        end
    end

endmodule

