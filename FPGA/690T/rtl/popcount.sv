`timescale 1ns / 1ps

// Popcount module: Count the number of 1s in a 64-bit bitmap
// Used to calculate child node address and nexthop address
// Fixed 64-bit implementation with tree-structured accumulation for optimal timing
// Note: Masking should be done outside this module using bitmask_low
module popcount (
    input [63:0] bitmap,  // 64-bit bitmap (should be pre-masked if needed)
    output reg [6:0] count  // Maximum value is 64, needs 7 bits
);

    // Divide 64 bits into 8 groups, each group 8 bits, each group internal popcount
    // Synthesis tool will automatically optimize into tree structure
    wire [3:0] group_count [7:0];  // Each group can have up to 8 1s, needs 4bit
    genvar i;
    generate
        for (i = 0; i < 8; i = i + 1) begin : gen_groups
            // Popcount for 8-bit group: using addition tree, synthesis tool will automatically optimize
            assign group_count[i] = bitmap[i*8+7] + bitmap[i*8+6] + 
                                    bitmap[i*8+5] + bitmap[i*8+4] + 
                                    bitmap[i*8+3] + bitmap[i*8+2] + 
                                    bitmap[i*8+1] + bitmap[i*8+0];
        end
    endgenerate

    // Add the results of 8 groups, 7bits needed
    wire [6:0] final_sum;
    assign final_sum = group_count[0] + group_count[1] + group_count[2] + group_count[3] + 
                       group_count[4] + group_count[5] + group_count[6] + group_count[7];

    always_comb begin
        count = final_sum;
    end

endmodule

