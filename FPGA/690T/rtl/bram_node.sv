`timescale 1ns / 1ps

// BRAM module for storing node information
// Each node is 256 bits: 3bit type, 22bit bmp, 16bit nexthopBitmapPointer,
// 22bit nexthopPointer, 64bit childBitmap, 22bit childPointer, 4bit StageID, 103bit reserved
// Force Vivado to infer Block RAM (not distributed RAM)
// (* ram_style = "block" *)
module bram_node #(
    parameter ADDR_WIDTH = 22,  // Address width (22 bits)
    parameter DATA_WIDTH = 256,  // Data width (256 bits)
    parameter DEPTH = 100000  // Memory depth
)(
    input clk,
    input [ADDR_WIDTH-1:0] addr,
    output reg [DATA_WIDTH-1:0] dout
);

    // Node structure: [reserved(103), StageID(4), childPointer(22), childBitmap(64), 
    //                  nexthopPointer(22), nexthopBitmapPointer(16), bmp(22), type(3)]
    (* ram_style = "block" *) reg [DATA_WIDTH-1:0] mem [0:DEPTH-1];
    
    always_ff @(posedge clk) begin
        dout <= mem[addr];
    end
    
    // Initialize memory (can be loaded from external source)
    initial begin
        // Initialize all memory to zero
        for (int i = 0; i < DEPTH; i++) begin
            mem[i] = 0;
        end
    end

endmodule

