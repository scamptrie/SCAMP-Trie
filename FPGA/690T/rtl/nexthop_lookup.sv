`timescale 1ns / 1ps

// Nexthop lookup module
// 5-cycle pipeline: calculates final nexthop from nexthop information
// Cycle 1: Calculate ip6 from ip64 and stage_id, calculate and register lookup_addr, request nexthop bitmap from BRAM
//          (Timing optimization: register lookup_addr to break long combinational path from ip6_cycle1)
// Cycle 2: Get nexthop bitmap, perform 6 parallel lookups using registered lookup_addr, find highest hit, register position_for_popcount
//          (Timing optimization: use registered lookup_addr_cycle1 to reduce combinational path)
// Cycle 3: Calculate popcount using registered position_for_popcount, register popcount result
//          (Timing optimization: bitmask and popcount calculation moved to cycle 3, using registered position_for_popcount_cycle2)
// Cycle 4: Calculate and register final address using registered popcount result, request nexthop from BRAM
//          (Timing optimization: only simple adder operation in cycle 4)
// Cycle 5: Get final nexthop result from BRAM
module nexthop_lookup (
    input clk,
    input valid,
    input [63:0] ip,  // 64-bit IP in pipeline
    input [3:0] stage_id,  // Stage ID indicating where lookup stopped
    input [15:0] nexthop_bitmap_ptr,
    input [21:0] nexthop_ptr,
    input [21:0] bmp,
    input [8:0] final_result,  // Final result [8]=valid, [7:0]=data
    
    // BRAM interfaces
    input [63:0] bram_nh_bitmap_data,  // Nexthop bitmap from BRAM (bram_nh_bitmap)
    input [7:0] bram_nexthop_data,     // Nexthop data from BRAM (bram_nexthop)
    
    output reg out_valid,
    output reg [7:0] nexthop,
    
    // BRAM read addresses
    output reg [15:0] bram_nh_bitmap_addr,  // Address for bram_nh_bitmap
    output reg [21:0] bram_nexthop_addr     // Address for bram_nexthop (registered to improve timing)
);

    // Pipeline stage 1 registers: Calculate ip6 and request bitmap
    reg valid_cycle1;
    reg [63:0] ip_cycle1;
    reg [3:0] stage_id_cycle1;
    reg [15:0] nexthop_bitmap_ptr_cycle1;
    reg [21:0] nexthop_ptr_cycle1;
    reg [21:0] bmp_cycle1;
    reg [8:0] final_result_cycle1;
    reg [5:0] ip6_cycle1;  // Extracted 6-bit IP
    reg [5:0] lookup_addr_cycle1 [5:0];  // Registered lookup addresses to break timing path
    
    // Pipeline stage 2 registers: Get bitmap, perform 6 parallel lookups, request popcount
    reg valid_cycle2;
    reg [21:0] nexthop_ptr_cycle2;
    reg [21:0] bmp_cycle2;
    reg [8:0] final_result_cycle2;
    reg [5:0] ip6_cycle2;
    reg [63:0] nexthop_bitmap_cycle2;
    
    // Pipeline stage 2.5 registers: Register intermediate results to break timing path
    // Register highest_hit_pos and position_for_popcount to reduce combinational path
    reg [5:0] highest_hit_pos_cycle2;  // Registered highest_hit_pos
    reg [5:0] position_for_popcount_cycle2;  // Registered position_for_popcount
    
    // Pipeline stage 3 registers: Calculate popcount, register popcount result
    reg valid_cycle3;
    reg [8:0] final_result_cycle3;
    reg [21:0] bmp_cycle3;
    reg [21:0] nexthop_ptr_cycle3;
    reg [6:0] popcount_result_cycle3;  // Store popcount result for address calculation (registered in cycle 3)
    
    // Pipeline stage 4 registers: Calculate final address, request nexthop
    reg valid_cycle4;
    reg [8:0] final_result_cycle4;
    reg [21:0] bmp_cycle4;
    reg [21:0] nexthop_ptr_cycle4;
    
    // Extract 6 bits from IP based on stage_id
    // Fixed bit extraction for each stage_id to avoid variable bit selection (faster synthesis)
    // stage_id=0 uses [3:0] with 2-bit padding, stage_id=10 uses [63:58], etc.
    logic [5:0] ip6_extract;
    always_comb begin
        case (stage_id)
            4'd0:  ip6_extract = {ip[3:0], 2'b0};
            4'd1:  ip6_extract = ip[9:4];
            4'd2:  ip6_extract = ip[15:10];
            4'd3:  ip6_extract = ip[21:16];
            4'd4:  ip6_extract = ip[27:22];
            4'd5:  ip6_extract = ip[33:28];
            4'd6:  ip6_extract = ip[39:34];
            4'd7:  ip6_extract = ip[45:40];
            4'd8:  ip6_extract = ip[51:46];
            4'd9:  ip6_extract = ip[57:52];
            4'd10: ip6_extract = ip[63:58];
            default: ip6_extract = 6'h0;
        endcase
    end
    
    // Calculate lookup addresses (combinational, will be registered in cycle 1)
    // If ip6 = [abcdef], lookups are: [1abcde], [1abcd], [1abc], [1ab], [1a], [1]
    wire [5:0] lookup_addr_comb [5:0];
    assign lookup_addr_comb[5] = {1'b1, ip6_extract[4:0]};  // [1abcde]
    assign lookup_addr_comb[4] = {1'b1, ip6_extract[4:1]};  // [1abcd]
    assign lookup_addr_comb[3] = {1'b1, ip6_extract[4:2]};  // [1abc]
    assign lookup_addr_comb[2] = {1'b1, ip6_extract[4:3]};  // [1ab]
    assign lookup_addr_comb[1] = {1'b1, ip6_extract[4]};    // [1a]
    assign lookup_addr_comb[0] = {1'b1};                    // [1]
    
    // Cycle 1: Calculate ip6, calculate and register lookup_addr, request nexthop bitmap from BRAM
    always_ff @(posedge clk) begin
        if (valid) begin
            valid_cycle1 <= 1'b1;
            ip_cycle1 <= ip;
            stage_id_cycle1 <= stage_id;
            nexthop_bitmap_ptr_cycle1 <= nexthop_bitmap_ptr;
            nexthop_ptr_cycle1 <= nexthop_ptr;
            bmp_cycle1 <= bmp;
            final_result_cycle1 <= final_result;
            ip6_cycle1 <= ip6_extract;
            
            // Register lookup addresses to break timing path from ip6_cycle1
            lookup_addr_cycle1[5] <= lookup_addr_comb[5];
            lookup_addr_cycle1[4] <= lookup_addr_comb[4];
            lookup_addr_cycle1[3] <= lookup_addr_comb[3];
            lookup_addr_cycle1[2] <= lookup_addr_comb[2];
            lookup_addr_cycle1[1] <= lookup_addr_comb[1];
            lookup_addr_cycle1[0] <= lookup_addr_comb[0];
            
            // Request nexthop bitmap from BRAM (only if final_result is not valid)
            if (!final_result[8]) begin
                bram_nh_bitmap_addr <= nexthop_bitmap_ptr;
            end else begin
                bram_nh_bitmap_addr <= 16'h0;
            end
        end else begin
            valid_cycle1 <= 1'b0;
        end
    end
    
    // Cycle 2: Get nexthop bitmap, perform 6 parallel lookups using registered lookup_addr, find highest hit
    // Use registered lookup_addr_cycle1 instead of calculating from ip6_cycle1 to reduce timing path
    // Perform 6 parallel lookups
    wire [5:0] hit;
    assign hit[5] = nexthop_bitmap_cycle2[lookup_addr_cycle1[5]];
    assign hit[4] = nexthop_bitmap_cycle2[lookup_addr_cycle1[4]];
    assign hit[3] = nexthop_bitmap_cycle2[lookup_addr_cycle1[3]];
    assign hit[2] = nexthop_bitmap_cycle2[lookup_addr_cycle1[2]];
    assign hit[1] = nexthop_bitmap_cycle2[lookup_addr_cycle1[1]];
    assign hit[0] = nexthop_bitmap_cycle2[lookup_addr_cycle1[0]];
    
    // Check if all hits are invalid (all hit bits are 0)
    wire all_hit_invalid;
    assign all_hit_invalid = (hit[5:0] == 6'b0);
    
    // Find the highest bit position where hit is 1
    // Priority encoder: find the highest index where hit[i] == 1
    // This is calculated in cycle 2 and registered to break timing path
    wire [5:0] highest_hit_pos;
    assign highest_hit_pos = hit[5] ? 6'd5 :
                            hit[4] ? 6'd4 :
                            hit[3] ? 6'd3 :
                            hit[2] ? 6'd2 :
                            hit[1] ? 6'd1 :
                            hit[0] ? 6'd0 : 6'd0;
    
    // Get the corresponding address for popcount
    // Set to 0 if all hits are invalid to prevent lookup_addr out of bounds
    // This is calculated in cycle 2 and registered to break timing path
    wire [5:0] position_for_popcount;
    assign position_for_popcount = all_hit_invalid ? 6'd0 : lookup_addr_cycle1[highest_hit_pos];
    
    always_ff @(posedge clk) begin
        if (valid_cycle1) begin
            valid_cycle2 <= 1'b1;
            nexthop_ptr_cycle2 <= nexthop_ptr_cycle1;
            bmp_cycle2 <= bmp_cycle1;
            ip6_cycle2 <= ip6_cycle1;
            
            // Get nexthop bitmap from BRAM (only if final_result is not valid)
            if (!final_result_cycle1[8]) begin
                nexthop_bitmap_cycle2 <= bram_nh_bitmap_data;
            end else begin
                nexthop_bitmap_cycle2 <= 64'h0;
            end
            
            // Register intermediate results to break timing path from ip6_cycle1 to popcount_result
            // This moves the calculation of highest_hit_pos and position_for_popcount to cycle 2
            // and registers them, reducing the combinational path in cycle 3
            highest_hit_pos_cycle2 <= highest_hit_pos;
            position_for_popcount_cycle2 <= position_for_popcount;
            
            // Update final_result_cycle2 based on all_hit_invalid
            // all_hit_invalid is calculated based on nexthop_bitmap_cycle2 which is updated in cycle 1
            // So in cycle 2, nexthop_bitmap_cycle2 is already the new value, and all_hit_invalid is valid
            if (final_result_cycle1[8]) begin
                // final_result is already valid, pass it through
                final_result_cycle2 <= final_result_cycle1;
            end else if (all_hit_invalid) begin
                // All hits are invalid, set final_result to use bmp directly
                final_result_cycle2 <= {1'b1, bmp_cycle1[7:0]};
            end else begin
                // Normal case, pass through final_result_cycle1
                final_result_cycle2 <= final_result_cycle1;
            end
        end else begin
            valid_cycle2 <= 1'b0;
            // Reset intermediate registers when not valid
            highest_hit_pos_cycle2 <= 6'd0;
            position_for_popcount_cycle2 <= 6'd0;
        end
    end
    
    // Cycle 3: Calculate popcount using registered position_for_popcount, register popcount result
    // Timing optimization: bitmask and popcount calculation moved to cycle 3, using registered position_for_popcount_cycle2
    // This breaks the long path: ip6_cycle1 -> lookup_addr -> hit -> position_for_popcount -> bitmask -> popcount
    // into shorter paths:
    // Path 1 (cycle 1): ip6_extract -> lookup_addr_cycle1 (registered)
    // Path 2 (cycle 2): lookup_addr_cycle1 -> hit -> position_for_popcount_cycle2 (registered)
    // Path 3 (cycle 3): position_for_popcount_cycle2 -> bitmask -> popcount -> popcount_result_cycle3 (registered)
    wire [63:0] nexthop_bitmap_masked_cycle3;
    wire [6:0] popcount_result_cycle3_comb;  // Combinational popcount result for cycle 3
    bitmask_low bitmask_inst_cycle3 (
        .position(position_for_popcount_cycle2),  // Use registered value from cycle 2
        .data(nexthop_bitmap_cycle2),
        .data_masked(nexthop_bitmap_masked_cycle3)
    );
    popcount popcount_inst_cycle3 (
        .bitmap(nexthop_bitmap_masked_cycle3),
        .count(popcount_result_cycle3_comb)
    );
    
    always_ff @(posedge clk) begin
        if (valid_cycle2) begin
            valid_cycle3 <= 1'b1;
            final_result_cycle3 <= final_result_cycle2;
            bmp_cycle3 <= bmp_cycle2;
            nexthop_ptr_cycle3 <= nexthop_ptr_cycle2;
            
            // Register popcount result in cycle 3 to break timing path
            // Path is now: position_for_popcount_cycle2 (registered) -> bitmask -> popcount -> popcount_result_cycle3 (registered)
            popcount_result_cycle3 <= popcount_result_cycle3_comb;
        end else begin
            valid_cycle3 <= 1'b0;
            popcount_result_cycle3 <= 7'h0;
        end
    end
    
    // Cycle 4: Calculate final address using registered popcount result, request nexthop from BRAM
    // Timing optimization: popcount_result_cycle3 is now registered in cycle 3, so cycle 4 only needs
    // a simple adder operation, significantly reducing the critical path
    // Path is now: popcount_result_cycle3 (registered) -> adder -> bram_nexthop_addr (registered)
    always_ff @(posedge clk) begin
        if (valid_cycle3) begin
            valid_cycle4 <= 1'b1;
            final_result_cycle4 <= final_result_cycle3;
            bmp_cycle4 <= bmp_cycle3;
            nexthop_ptr_cycle4 <= nexthop_ptr_cycle3;
            
            // Calculate and register BRAM address in cycle 4
            // This is now a short path: popcount_result_cycle3 (registered) -> adder -> bram_nexthop_addr
            // BRAM will read address in cycle 4 and output data in cycle 5
            if (!final_result_cycle3[8]) begin
                bram_nexthop_addr <= nexthop_ptr_cycle3 + popcount_result_cycle3;
            end else begin
                bram_nexthop_addr <= 22'h0;
            end
        end else begin
            valid_cycle4 <= 1'b0;
            bram_nexthop_addr <= 22'h0;
        end
    end
    
    // Cycle 5 (output): Get final nexthop result from BRAM
    always_ff @(posedge clk) begin
        if (valid_cycle4) begin
            if (final_result_cycle4[8]) begin
                // final_result is valid (either from input or set when all hits are invalid), use it directly
                nexthop <= final_result_cycle4[7:0];
            end else begin
                // Read nexthop value from BRAM
                nexthop <= bram_nexthop_data;
            end
            out_valid <= 1'b1;
        end else begin
            out_valid <= 1'b0;
        end
    end

endmodule
