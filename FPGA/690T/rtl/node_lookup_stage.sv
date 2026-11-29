`timescale 1ns / 1ps

// Node lookup stage module (Stages 2-12, reusable)
// Four-stage internal pipeline (optimized for timing):
// - Stage 1: Check if stage_id_in matches this stage, extract IP bits, request BRAM read
// - Stage 2: Register node_data from BRAM (short path to break timing from BRAM output)
// - Stage 3: Parse node_data_reg, check child_bitmap, calculate popcount if needed
// - Stage 4: Calculate final output (out_node_addr, etc.) based on popcount result
// Each stage extracts 6 bits from IP and looks up child node
// Note: STAGE_ID=10 is the first lookup step (extracts [63:58])
//       STAGE_ID=0 is the last lookup step (extracts [3:0] with 2-bit padding)
// Timing optimization: Stage 2 registers BRAM output to break long combinational path

// ============================================================================
// Node Data Structures
// ============================================================================

// ChildInfo (Info to Locate a Child, 32 bits)
typedef struct packed {
    logic [21:0] node_addr;     // 22-bit Node Address (in Stage <stage_id>)
    logic [ 3:0] stage_id;      //  4-bit Stage ID of this Child
    logic [ 5:0] ip_chunk;      //  6-bit IP Chunk to Locate the Child
} child_info_t;

// PrefixInfo (Info about a Prefix, 94 bits)
typedef struct packed {
    logic [21:0] nexthop;       // 22-bit Nexthop
    logic [ 7:0] valid_len;     //  8-bit Valid Length of the Prefix
    logic [63:0] ip_chunk;      // 64-bit IP Chunk of the Prefix
} prefix_info_t;

// Type 1 (<= 2 Children, 128 bit)
typedef struct packed {
    logic [ 0:0] reserved;              //  1-bit Reserved (to align 128 bits)
    child_info_t child_info_1;          // 32-bit Child[1]
    child_info_t child_info_0;          // 32-bit Child[0]
    logic [21:0] nexthop_ptr;           // 22-bit Nexthop Pointer
    logic [15:0] nexthop_bitmap_ptr;    // 16-bit Nexthop Bitmap Pointer
    logic [21:0] bmp;                   // 22-bit Best Matching Prefix
    logic [ 2:0] node_type;             //  3-bit Node Type
} node_type1_t;

// Type 2 (<= 6 Children, 256 bit)
typedef struct packed {
    logic [ 0:0] reserved;              //  1-bit Reserved (to align 256 bits)
    child_info_t child_info_5;          // 32-bit Child[5]
    child_info_t child_info_4;          // 32-bit Child[4]
    child_info_t child_info_3;          // 32-bit Child[3]
    child_info_t child_info_2;          // 32-bit Child[2]
    child_info_t child_info_1;          // 32-bit Child[1]
    child_info_t child_info_0;          // 32-bit Child[0]
    logic [21:0] nexthop_ptr;           // 22-bit Nexthop Pointer
    logic [15:0] nexthop_bitmap_ptr;    // 16-bit Nexthop Bitmap Pointer
    logic [21:0] bmp;                   // 22-bit Best Matching Prefix
    logic [ 2:0] node_type;             //  3-bit Node Type
} node_type2_t;

// Type 3 (> 6 Children, N-continuous children with 0~3 free nodes, 256 bit)
typedef struct packed {
    logic [ 6:0] reserved;              //  7-bit reserved (to align 256 bits)
    child_info_t child_info_2;          // 32-bit Child[2]
    child_info_t child_info_1;          // 32-bit Child[1]
    child_info_t child_info_0;          // 32-bit Child[0]
    logic [ 3:0] child_stage_id;        //  4-bit Stage ID of all Children
    logic [21:0] child_ptr;             // 22-bit Child Pointer
    logic [63:0] child_bitmap;          // 64-bit Child Bitmap
    logic [21:0] nexthop_ptr;           // 22-bit Nexthop Pointer
    logic [15:0] nexthop_bitmap_ptr;    // 16-bit Nexthop Bitmap Pointer
    logic [21:0] bmp;                   // 22-bit Best Matching Prefix
    logic [ 2:0] node_type;             //  3-bit Node Type
} node_type3_t;

// Type 4 (1 prefix, 128 bit)
typedef struct packed {
    logic [ 8:0] reserved;              //  9-bit reserved (to align 128 bits)
    prefix_info_t prefix_info;          // 94-bit Prefix Info
    logic [21:0] bmp;                   // 22-bit Best Matching Prefix
    logic [ 2:0] node_type;             //  3-bit Node Type
} node_type4_t;

// Type 5 (2 prefixes, 256 bit)
typedef struct packed {
    logic [42:0] reserved;              // 43-bit reserved (to align 256 bits)
    prefix_info_t prefix_info_1;        // 94-bit Prefix Info[1]
    prefix_info_t prefix_info_0;        // 94-bit Prefix Info[0]
    logic [21:0] bmp;                   // 22-bit Best Matching Prefix
    logic [ 2:0] node_type;             //  3-bit Node Type
} node_type5_t;

// NodeInfo (All Info about a Node, to be passed through the pipeline without alignment, 533 bit)
typedef struct packed {
    child_info_t child_info_5;          // 32-bit Child[5] (1, 2, 3)
    child_info_t child_info_4;          // 32-bit Child[4] (1, 2, 3)
    child_info_t child_info_3;          // 32-bit Child[3] (1, 2, 3)
    child_info_t child_info_2;          // 32-bit Child[2] (1, 2, 3)
    child_info_t child_info_1;          // 32-bit Child[1] (1, 2, 3)
    child_info_t child_info_0;          // 32-bit Child[0] (1, 2, 3)
    logic [ 3:0] child_stage_id;        //  4-bit Stage ID of all Children (3)
    logic [21:0] child_ptr;             // 22-bit Child Pointer (3)
    logic [63:0] child_bitmap;          // 64-bit Child Bitmap (3)
    prefix_info_t prefix_info_1;        // 94-bit Prefix Info[1] (4, 5)
    prefix_info_t prefix_info_0;        // 94-bit Prefix Info[0] (4, 5)
    logic [21:0] nexthop_ptr;           // 22-bit Nexthop Pointer (1, 2, 3)
    logic [15:0] nexthop_bitmap_ptr;    // 16-bit Nexthop Bitmap Pointer (1, 2, 3)
    logic [21:0] bmp;                   // 22-bit Best Matching Prefix (All)
    logic [ 2:0] node_type;             //  3-bit Node Type (All)
} node_info_t;

module node_lookup_stage #(
    parameter STAGE_ID = 0  // Stage ID of this module (10=first step, 0=last step)
)(
    input clk,
    input valid,
    input [63:0] ip,  // 64-bit IP from hash lookup
    input [3:0] stage_id_in,        // Stage ID from previous stage
    input [21:0] node_addr_in,      // Node address from previous stage
    input [15:0] nexthop_bitmap_ptr_in,  // Nexthop bitmap pointer (passed through)
    input [21:0] nexthop_ptr_in,    // Nexthop pointer (passed through)
    input [21:0] bmp_in,            // BMP from previous stage (passed through)
    input [8:0] final_result_in,    // Final result from previous stage [8]=valid, [7:0]=data
    
    // Node BRAM interface
    input [255:0] node_data,        // Node data from BRAM (1-cycle latency)
    
    output reg out_valid,
    output reg [63:0] out_ip,  // 64-bit IP in pipeline
    output reg [3:0] out_stage_id,
    output reg [21:0] out_node_addr,
    output reg [15:0] out_nexthop_bitmap_ptr,
    output reg [21:0] out_nexthop_ptr,
    output reg [21:0] out_bmp,
    output reg [8:0] out_final_result,
    
    // BRAM read address
    output reg [21:0] bram_addr
);

    // Four-stage pipeline registers
    // Stage 1: Check stage_id_in match, extract IP bits, request BRAM read
    reg valid_stage1;
    reg [63:0] ip_stage1;
    reg [3:0] stage_id_in_stage1;
    reg [21:0] node_addr_in_stage1;
    reg [15:0] nexthop_bitmap_ptr_in_stage1;
    reg [21:0] nexthop_ptr_in_stage1;
    reg [21:0] bmp_in_stage1;
    reg [8:0] final_result_in_stage1;
    reg [5:0] ip6_stage1;  // Extracted 6-bit IP
    reg node_addr_odd_stage1;  // LSB of original node_addr_in (for odd/even check)
    
    // Stage 2: Register node_data from BRAM (simple register, short path to break timing)
    reg valid_stage2;
    reg [255:0] node_data_reg;  // Registered node_data from BRAM
    reg [63:0] ip_stage2;
    reg [3:0] stage_id_in_stage2;
    reg [21:0] node_addr_in_stage2;
    reg [15:0] nexthop_bitmap_ptr_in_stage2;
    reg [21:0] nexthop_ptr_in_stage2;
    reg [21:0] bmp_in_stage2;
    reg [8:0] final_result_in_stage2;
    reg [5:0] ip6_stage2;
    reg node_addr_odd_stage2;  // LSB of original node_addr_in (for odd/even check)
    
    // Stage 3: Parse node_data_reg, check child_bitmap, calculate popcount if needed
    reg valid_stage3;
    reg [63:0] ip_stage3;
    reg [3:0] stage_id_in_stage3;
    reg [21:0] node_addr_in_stage3;
    reg [15:0] nexthop_bitmap_ptr_in_stage3;
    reg [21:0] nexthop_ptr_in_stage3;
    reg [21:0] bmp_in_stage3;
    reg [8:0] final_result_in_stage3;
    reg [5:0] ip6_stage3;
    node_info_t node_info_stage3;
    reg node_addr_odd_stage3;  // LSB of original node_addr_in (for odd/even check)
    reg [63:0] child_bitmap_stage3;  // Store child_bitmap for popcount calculation
    reg [5:0] ip6_for_popcount_stage3;  // Store ip6 for popcount calculation
    
    // Stage 3: nexthop_bitmap_ptr and nexthop_ptr extracted directly from node_data (moved to break timing path)
    // These fields are extracted directly from node_data_adjusted in stage3 always_ff block,
    // avoiding the complex node_info parsing combinational logic
    reg [15:0] nexthop_bitmap_ptr_stage3;  // Nexthop bitmap pointer from node_data
    reg [21:0] nexthop_ptr_stage3;  // Nexthop pointer from node_data
    
    // Stage 4: Calculate final output based on popcount result
    reg [6:0] popcount_result_stage4;  // Popcount result from stage3, stored for stage4 use
    
    // Stage 4: Type4/5 prefix matching results (calculated from stage3 registered data)
    reg type45_match_found_stage4;  // Prefix match found result
    reg [1:0] type45_best_match_idx_stage4;  // Best match index
    reg [7:0] type45_final_nexthop_stage4;  // Final nexthop from prefix matching
    
    // Stage 4 pipeline registers (for proper timing alignment)
    reg valid_stage4;
    reg [63:0] ip_stage4;
    reg [3:0] stage_id_in_stage4;
    reg [21:0] node_addr_in_stage4;
    reg [15:0] nexthop_bitmap_ptr_in_stage4;
    reg [21:0] nexthop_ptr_in_stage4;
    reg [21:0] bmp_in_stage4;
    reg [8:0] final_result_in_stage4;
    reg [5:0] ip6_stage4;
    node_info_t node_info_stage4;
    reg node_addr_odd_stage4;
    reg [15:0] nexthop_bitmap_ptr_stage4;
    reg [21:0] nexthop_ptr_stage4;
    
    // Extract 6 bits from IP based on stage ID
    // S10 (STAGE_ID=10) uses bits [63:58], S9 (STAGE_ID=9) uses [57:52], 
    // ..., S0 (STAGE_ID=0) uses [3:0] with 2 trailing 0s
    // Fixed bit extraction for each STAGE_ID to avoid variable bit selection
    wire [5:0] ip6_extract;
    generate
        if (STAGE_ID == 0) begin
            assign ip6_extract = {ip[3:0], 2'b0};
        end else if (STAGE_ID == 1) begin
            assign ip6_extract = ip[9:4];
        end else if (STAGE_ID == 2) begin
            assign ip6_extract = ip[15:10];
        end else if (STAGE_ID == 3) begin
            assign ip6_extract = ip[21:16];
        end else if (STAGE_ID == 4) begin
            assign ip6_extract = ip[27:22];
        end else if (STAGE_ID == 5) begin
            assign ip6_extract = ip[33:28];
        end else if (STAGE_ID == 6) begin
            assign ip6_extract = ip[39:34];
        end else if (STAGE_ID == 7) begin
            assign ip6_extract = ip[45:40];
        end else if (STAGE_ID == 8) begin
            assign ip6_extract = ip[51:46];
        end else if (STAGE_ID == 9) begin
            assign ip6_extract = ip[57:52];
        end else if (STAGE_ID == 10) begin
            assign ip6_extract = ip[63:58];
        end
    endgenerate
    
    // BRAM address calculation (combinational, so BRAM can read in the same cycle)
    // Send addr/2 (right shift by 1) to BRAM
    always_comb begin
        if (valid && (stage_id_in == STAGE_ID)) begin
            bram_addr = node_addr_in >> 1;  // Divide by 2 (right shift by 1)
        end else begin
            bram_addr = 22'h0;
        end
    end
    
    // Stage 1: Check if stage_id_in matches this stage, extract IP bits, request BRAM read
    // If stage_id_in != STAGE_ID, pass through all data without any processing
    always_ff @(posedge clk) begin
        if (valid) begin
            // Check if this stage should work
            if (stage_id_in == STAGE_ID) begin
                // This stage is active, process the data
                valid_stage1 <= 1'b1;
                ip_stage1 <= ip;
                stage_id_in_stage1 <= stage_id_in;
                node_addr_in_stage1 <= node_addr_in;
                nexthop_bitmap_ptr_in_stage1 <= nexthop_bitmap_ptr_in;
                nexthop_ptr_in_stage1 <= nexthop_ptr_in;
                bmp_in_stage1 <= bmp_in;
                final_result_in_stage1 <= final_result_in;
                // Extract IP bits
                ip6_stage1 <= ip6_extract;
                // Save LSB of original address for odd/even check
                node_addr_odd_stage1 <= node_addr_in[0];
            end else begin
                // Not this stage's turn, pass through all data without any processing
                valid_stage1 <= 1'b1;
                ip_stage1 <= ip;
                stage_id_in_stage1 <= stage_id_in;
                node_addr_in_stage1 <= node_addr_in;
                nexthop_bitmap_ptr_in_stage1 <= nexthop_bitmap_ptr_in;
                nexthop_ptr_in_stage1 <= nexthop_ptr_in;
                bmp_in_stage1 <= bmp_in;
                final_result_in_stage1 <= final_result_in;
                // These fields are not used when not this stage, but set to default to avoid issues
                ip6_stage1 <= 6'h0;
                node_addr_odd_stage1 <= 1'b0;
            end
        end else begin
            valid_stage1 <= 1'b0;
        end
    end
    
    // Stage 2: Parse node data, check child_bitmap, calculate popcount if needed
    // Node data fields extraction (combinational)
    // The parsed results are used in Cycle1 for popcount, and stored to stage2 registers
    // at the clock edge for use in Cycle2 (e.g., child_addr calculation).
    
    node_info_t node_info;
    node_type1_t node_type1;
    node_type2_t node_type2;
    node_type3_t node_type3;
    node_type4_t node_type4;
    node_type5_t node_type5;
    
    // Stage 2: Register node_data from BRAM to break timing path
    // This creates a short path from BRAM output to register, then parsing happens in next cycle
    always_ff @(posedge clk) begin
        valid_stage2 <= valid_stage1;
        if (valid_stage1) begin
            // Pass through all input data
            ip_stage2 <= ip_stage1;
            stage_id_in_stage2 <= stage_id_in_stage1;
            node_addr_in_stage2 <= node_addr_in_stage1;
            nexthop_bitmap_ptr_in_stage2 <= nexthop_bitmap_ptr_in_stage1;
            nexthop_ptr_in_stage2 <= nexthop_ptr_in_stage1;
            bmp_in_stage2 <= bmp_in_stage1;
            final_result_in_stage2 <= final_result_in_stage1;
            
            // Register node_data from BRAM (short path, breaks timing)
            if (stage_id_in_stage1 == STAGE_ID) begin
                node_data_reg <= node_data;  // Simple register, short timing path
                ip6_stage2 <= ip6_stage1;
                node_addr_odd_stage2 <= node_addr_odd_stage1;
            end else begin
                node_data_reg <= 256'h0;  // Not used when not this stage
                ip6_stage2 <= 6'h0;
                node_addr_odd_stage2 <= 1'b0;
            end
        end
    end
    
    // Adjust node_data_reg based on original address parity (using stage2 registered data)
    // If original addr is even: use node_data_reg as-is
    // If original addr is odd: use high(left) 128 bits of node_data_reg
    // Only adjust when this stage is active (stage_id_in_stage2 == STAGE_ID)
    wire [255:0] node_data_adjusted;
    assign node_data_adjusted = (stage_id_in_stage2 == STAGE_ID) ?
                                 (node_addr_odd_stage2 ? 
                                  {128'b0, node_data_reg[255:128]} : 
                                  node_data_reg) :
                                 256'h0;  // Not used when not this stage
    
    // Extract nexthop_bitmap_ptr and nexthop_ptr directly from node_data_adjusted (to break timing path)
    // These fields are at the same position for Type1/2/3: [40:25] for nexthop_bitmap_ptr, [62:41] for nexthop_ptr
    // Only extract for Type1/2/3 (Type4/5 don't have these fields)
    wire [2:0] node_type_from_data;  // Extract node_type directly from node_data_adjusted
    wire [15:0] nexthop_bitmap_ptr_from_data;  // Extract nexthop_bitmap_ptr directly
    wire [21:0] nexthop_ptr_from_data;  // Extract nexthop_ptr directly
    
    assign node_type_from_data = node_data_adjusted[2:0];
    assign nexthop_bitmap_ptr_from_data = node_data_adjusted[40:25];
    assign nexthop_ptr_from_data = node_data_adjusted[62:41];
    
    // Extract node fields based on node type
    // Stage 3: Parse node_data_reg (using node_data_adjusted), extract all fields based on node type
    // For Type1/2, set unused child_info ip_chunk to 6'h3F to prevent matching
    // Optimized: directly extract fields from node_data_adjusted without intermediate type conversions
    // Now has full clock cycle for parsing (from node_data_reg register)
    always_comb begin
        node_info = '0;
        
        node_info.node_type = node_data_adjusted[2:0];
        node_info.bmp = node_data_adjusted[24:3];
        
        case (node_info.node_type)
            3'd1: begin // Type 1 (<= 2 Children)
                node_type1[127:0] = node_data_adjusted[127:0];
                node_info.nexthop_bitmap_ptr = node_type1.nexthop_bitmap_ptr;
                node_info.nexthop_ptr = node_type1.nexthop_ptr;
                // Copy valid child_info
                node_info.child_info_0 = node_type1.child_info_0;
                node_info.child_info_1 = node_type1.child_info_1;
                // Set unused child_info[5:2] ip_chunk to 6'h3F to prevent matching
                // Note: child_info_t field order after reversal: node_addr, stage_id, ip_chunk
                node_info.child_info_2 = '{node_addr: 22'h0, stage_id: 4'h0, ip_chunk: 6'h3F};
                node_info.child_info_3 = '{node_addr: 22'h0, stage_id: 4'h0, ip_chunk: 6'h3F};
                node_info.child_info_4 = '{node_addr: 22'h0, stage_id: 4'h0, ip_chunk: 6'h3F};
                node_info.child_info_5 = '{node_addr: 22'h0, stage_id: 4'h0, ip_chunk: 6'h3F};
            end
            3'd2: begin // Type 2 (<= 6 Children)
                node_type2[255:0] = node_data_adjusted[255:0];
                node_info.nexthop_bitmap_ptr = node_type2.nexthop_bitmap_ptr;
                node_info.nexthop_ptr = node_type2.nexthop_ptr;
                // All 6 child_info slots are valid for Type2
                node_info.child_info_0 = node_type2.child_info_0;
                node_info.child_info_1 = node_type2.child_info_1;
                node_info.child_info_2 = node_type2.child_info_2;
                node_info.child_info_3 = node_type2.child_info_3;
                node_info.child_info_4 = node_type2.child_info_4;
                node_info.child_info_5 = node_type2.child_info_5;
            end
            3'd3: begin // Type 3 (> 6 Children)
                node_type3[255:0] = node_data_adjusted[255:0];
                node_info.nexthop_bitmap_ptr = node_type3.nexthop_bitmap_ptr;
                node_info.nexthop_ptr = node_type3.nexthop_ptr;
                node_info.child_bitmap = node_type3.child_bitmap;
                node_info.child_ptr = node_type3.child_ptr;
                node_info.child_stage_id = node_type3.child_stage_id;
                // Copy valid child_info[2:0]
                node_info.child_info_0 = node_type3.child_info_0;
                node_info.child_info_1 = node_type3.child_info_1;
                node_info.child_info_2 = node_type3.child_info_2;
                // Set unused child_info[5:3] ip_chunk to 6'h3F to prevent matching
                // Note: child_info_t field order after reversal: node_addr, stage_id, ip_chunk
                node_info.child_info_3 = '{node_addr: 22'h0, stage_id: 4'h0, ip_chunk: 6'h3F};
                node_info.child_info_4 = '{node_addr: 22'h0, stage_id: 4'h0, ip_chunk: 6'h3F};
                node_info.child_info_5 = '{node_addr: 22'h0, stage_id: 4'h0, ip_chunk: 6'h3F};
            end
            3'd4: begin // Type 4 (1 prefix)
                node_type4[127:0] = node_data_adjusted[127:0];
                node_info.prefix_info_0 = node_type4.prefix_info;
                // prefix_info_1 is unused, keep default
            end
            3'd5: begin // Type 5 (2 prefixes)
                node_type5[255:0] = node_data_adjusted[255:0];
                node_info.prefix_info_0 = node_type5.prefix_info_0;
                node_info.prefix_info_1 = node_type5.prefix_info_1;
            end
        endcase
    end
    
    // Popcount: count number of 1s before current position in child_bitmap
    // Delay popcount calculation by one cycle to break timing path from BRAM output
    // Stage 2: Register node_data from BRAM
    // Stage 3: Parse node_data_reg to get child_bitmap, register child_bitmap_stage3
    // Stage 3->Stage 4: Calculate popcount (combinational) using child_bitmap_stage3
    // Stage 4: Register popcount result, use for child_addr calculation
    // First mask the bitmap to keep only low position bits, then count
    wire [63:0] child_bitmap_masked;
    wire [6:0] popcount_result;
    bitmask_low bitmask_inst (
        .position(ip6_for_popcount_stage3),
        .data(child_bitmap_stage3),
        .data_masked(child_bitmap_masked)
    );
    popcount popcount_inst (
        .bitmap(child_bitmap_masked),
        .count(popcount_result)
    );

    // ============================================================================
    // Type4/5 Prefix Matching Logic (moved to stage3->stage4 to break timing path)
    // Calculate using stage3 registered data (node_info_stage3 and ip_stage3)
    // This breaks the timing path from BRAM dout to type45_final_nexthop register
    // ============================================================================

    // Stage 3: Parse node_data_reg and store parsed results
    // Now uses node_data_reg (registered in stage2) and has full clock cycle for parsing
    // If stage_id_in_stage2 != STAGE_ID, pass through all data without any processing
    always_ff @(posedge clk) begin
        valid_stage3 <= valid_stage2;
        if (valid_stage2) begin
            // Pass through all input data
            ip_stage3 <= ip_stage2;
            stage_id_in_stage3 <= stage_id_in_stage2;
            node_addr_in_stage3 <= node_addr_in_stage2;
            nexthop_bitmap_ptr_in_stage3 <= nexthop_bitmap_ptr_in_stage2;
            nexthop_ptr_in_stage3 <= nexthop_ptr_in_stage2;
            bmp_in_stage3 <= bmp_in_stage2;
            final_result_in_stage3 <= final_result_in_stage2;
            
            // Check if this stage should work
            if (stage_id_in_stage2 == STAGE_ID) begin
                // This stage is active, process the data
                ip6_stage3 <= ip6_stage2;
                node_addr_odd_stage3 <= node_addr_odd_stage2;
                // Store node_info for use in stage4 (parsed from node_data_reg, has full clock cycle)
                node_info_stage3 <= node_info;
                // Store child_bitmap and ip6 for popcount calculation in stage 3 (to break timing path)
                child_bitmap_stage3 <= node_info.child_bitmap;
                ip6_for_popcount_stage3 <= ip6_stage2;
                // Store nexthop_bitmap_ptr and nexthop_ptr directly from node_data (moved to break timing path)
                // Extract directly from node_data_adjusted, avoiding complex node_info parsing
                // Only valid for Type1/2/3 (Type4/5 don't have these fields)
                if ((node_type_from_data == 3'd1) || (node_type_from_data == 3'd2) || (node_type_from_data == 3'd3)) begin
                    nexthop_bitmap_ptr_stage3 <= nexthop_bitmap_ptr_from_data;
                    nexthop_ptr_stage3 <= nexthop_ptr_from_data;
                end else begin
                    // Not Type1/2/3, set to default values
                    nexthop_bitmap_ptr_stage3 <= 16'h0;
                    nexthop_ptr_stage3 <= 22'h0;
                end
                // Type4/5 prefix matching is now calculated in stage3->stage4 using registered data
                // No need to store intermediate results here
            end else begin
                // Not this stage, pass through data without processing
                // These fields are not used when not this stage, but set to default to avoid issues
                ip6_stage3 <= 6'h0;
                node_addr_odd_stage3 <= 1'b0;
                node_info_stage3 <= '0;
                child_bitmap_stage3 <= 64'h0;
                ip6_for_popcount_stage3 <= 6'h0;
                nexthop_bitmap_ptr_stage3 <= 16'h0;
                nexthop_ptr_stage3 <= 22'h0;
            end
        end
    end
    
    // ============================================================================
    // Type4/5 Prefix Matching Logic (stage3->stage4, using registered data)
    // Calculate using stage3 registered data (node_info_stage3 and ip_stage3)
    // This breaks the timing path from BRAM dout
    // ============================================================================
    // Extract valid_len for each prefix (from node_info_stage3 registered data)
    wire [7:0] type45_prefix_valid_len_stage3 [1:0];
    assign type45_prefix_valid_len_stage3[0] = node_info_stage3.prefix_info_0.valid_len;
    assign type45_prefix_valid_len_stage3[1] = node_info_stage3.prefix_info_1.valid_len;
    
    // Extract valid_len for prefix_mask modules
    wire [6:0] valid_len_0_stage3, valid_len_1_stage3;
    assign valid_len_0_stage3 = type45_prefix_valid_len_stage3[0][6:0];
    assign valid_len_1_stage3 = type45_prefix_valid_len_stage3[1][6:0];
    
    // Prefix mask modules (using stage3 registered data)
    wire [63:0] ip_masked_0_stage3, ip_masked_1_stage3;
    wire [63:0] prefix_masked_0_stage3, prefix_masked_1_stage3;
    
    prefix_mask prefix_mask_ip_0_stage3 (
        .valid_len(valid_len_0_stage3),
        .data(ip_stage3),
        .data_masked(ip_masked_0_stage3)
    );
    prefix_mask prefix_mask_prefix_0_stage3 (
        .valid_len(valid_len_0_stage3),
        .data(node_info_stage3.prefix_info_0.ip_chunk),
        .data_masked(prefix_masked_0_stage3)
    );
    prefix_mask prefix_mask_ip_1_stage3 (
        .valid_len(valid_len_1_stage3),
        .data(ip_stage3),
        .data_masked(ip_masked_1_stage3)
    );
    prefix_mask prefix_mask_prefix_1_stage3 (
        .valid_len(valid_len_1_stage3),
        .data(node_info_stage3.prefix_info_1.ip_chunk),
        .data_masked(prefix_masked_1_stage3)
    );
    
    // Check matches (only check if valid_len > 0)
    wire [1:0] type45_match_raw_stage3;
    assign type45_match_raw_stage3[0] = (type45_prefix_valid_len_stage3[0] > 0) && (ip_masked_0_stage3 == prefix_masked_0_stage3);
    assign type45_match_raw_stage3[1] = (type45_prefix_valid_len_stage3[1] > 0) && (ip_masked_1_stage3 == prefix_masked_1_stage3);
    
    // Mask match results based on node type
    wire [1:0] type45_match_stage3;
    assign type45_match_stage3[0] = type45_match_raw_stage3[0];
    assign type45_match_stage3[1] = (node_info_stage3.node_type == 3'd4) ? 1'b0 :
                                     (node_info_stage3.node_type == 3'd5) ? type45_match_raw_stage3[1] :
                                     1'b0;
    
    // Find best match and final nexthop (combinational logic for stage4 register)
    wire type45_match_found_stage3;
    wire [1:0] type45_best_match_idx_stage3;
    wire [7:0] type45_final_nexthop_stage3;
    
    assign type45_match_found_stage3 = |type45_match_stage3;
    assign type45_best_match_idx_stage3 = (type45_match_stage3[1] && type45_match_stage3[0] && 
                                           (type45_prefix_valid_len_stage3[1] > type45_prefix_valid_len_stage3[0])) ? 2'd1 :
                                           (type45_match_stage3[0]) ? 2'd0 :
                                           (type45_match_stage3[1]) ? 2'd1 : 2'd0;
    
    assign type45_final_nexthop_stage3 = type45_match_found_stage3 ? 
                                         ((type45_best_match_idx_stage3 == 2'd0) ? node_info_stage3.prefix_info_0.nexthop[7:0] :
                                         node_info_stage3.prefix_info_1.nexthop[7:0]) :
                                         node_info_stage3.bmp[7:0];

    // Stage 4: Register popcount result and Type4/5 prefix matching results from stage 3
    // Also pipeline stage3 data to stage4 for proper timing alignment
    always_ff @(posedge clk) begin
        valid_stage4 <= valid_stage3;
        if (valid_stage3) begin
            // Pipeline stage3 data to stage4
            ip_stage4 <= ip_stage3;
            stage_id_in_stage4 <= stage_id_in_stage3;
            node_addr_in_stage4 <= node_addr_in_stage3;
            nexthop_bitmap_ptr_in_stage4 <= nexthop_bitmap_ptr_in_stage3;
            nexthop_ptr_in_stage4 <= nexthop_ptr_in_stage3;
            bmp_in_stage4 <= bmp_in_stage3;
            final_result_in_stage4 <= final_result_in_stage3;
            ip6_stage4 <= ip6_stage3;
            node_info_stage4 <= node_info_stage3;
            node_addr_odd_stage4 <= node_addr_odd_stage3;
            nexthop_bitmap_ptr_stage4 <= nexthop_bitmap_ptr_stage3;
            nexthop_ptr_stage4 <= nexthop_ptr_stage3;
            
            if (stage_id_in_stage3 == STAGE_ID) begin
                // Register popcount result from stage 3 for use in stage 4
                popcount_result_stage4 <= popcount_result;
                // Register Type4/5 prefix matching results (only for Type4/5)
                if ((node_info_stage3.node_type == 3'd4) || (node_info_stage3.node_type == 3'd5)) begin
                    type45_match_found_stage4 <= type45_match_found_stage3;
                    type45_best_match_idx_stage4 <= type45_best_match_idx_stage3;
                    type45_final_nexthop_stage4 <= type45_final_nexthop_stage3;
                end else begin
                    // Not Type4/5, set to default values
                    type45_match_found_stage4 <= 1'b0;
                    type45_best_match_idx_stage4 <= 2'd0;
                    type45_final_nexthop_stage4 <= 8'h0;
                end
            end else begin
                popcount_result_stage4 <= 7'h0;
                type45_match_found_stage4 <= 1'b0;
                type45_best_match_idx_stage4 <= 2'd0;
                type45_final_nexthop_stage4 <= 8'h0;
            end
        end
    end
    
    // Calculate child node address for Type3
    // Use stored popcount_result_stage4 from stage3 (no redundant calculation)
    wire [21:0] child_addr;
    assign child_addr = node_info_stage4.child_ptr + popcount_result_stage4;
    
    // ============================================================================
    // Unified Child Info Matching Logic: Parallel match ip6 with child_info ip_chunk
    // Used for Type1 (2 children), Type2 (6 children), and Type3 (3 children)
    // Updated to use stage4 registered data for proper timing alignment
    // ============================================================================
    wire [5:0] child_info_match;  // Match results for all 6 child_info slots
    wire [5:0] child_info_match_masked;  // Masked match results based on node type
    wire child_info_match_found;
    wire [2:0] child_info_match_idx;  // Index of first match
    reg [3:0] child_info_match_stage_id;
    reg [21:0] child_info_match_node_addr;
    
    // Parallel matching: compare ip6_stage4 with all child_info ip_chunk (using stage4 registered data)
    assign child_info_match[0] = (node_info_stage4.child_info_0.ip_chunk == ip6_stage4);
    assign child_info_match[1] = (node_info_stage4.child_info_1.ip_chunk == ip6_stage4);
    assign child_info_match[2] = (node_info_stage4.child_info_2.ip_chunk == ip6_stage4);
    assign child_info_match[3] = (node_info_stage4.child_info_3.ip_chunk == ip6_stage4);
    assign child_info_match[4] = (node_info_stage4.child_info_4.ip_chunk == ip6_stage4);
    assign child_info_match[5] = (node_info_stage4.child_info_5.ip_chunk == ip6_stage4);
    
    // Mask match results based on node type:
    // Type1: only check child_info[1:0] (mask [5:2])
    // Type2: check all child_info[5:0] (no mask)
    // Type3: only check child_info[2:0] (mask [5:3])
    assign child_info_match_masked = (node_info_stage4.node_type == 3'd1) ? {4'b0, child_info_match[1:0]} :
                                      (node_info_stage4.node_type == 3'd2) ? child_info_match[5:0] :
                                      (node_info_stage4.node_type == 3'd3) ? {3'b0, child_info_match[2:0]} :
                                      6'b0;
    
    // Find first match (priority encoder)
    assign child_info_match_found = |child_info_match_masked;
    assign child_info_match_idx = child_info_match_masked[5] ? 3'd5 :
                                   child_info_match_masked[4] ? 3'd4 :
                                   child_info_match_masked[3] ? 3'd3 :
                                   child_info_match_masked[2] ? 3'd2 :
                                   child_info_match_masked[1] ? 3'd1 :
                                   child_info_match_masked[0] ? 3'd0 : 3'd0;
    
    // Get matched child_info using case statement for 6-input MUX (more efficient than nested ternary)
    always_comb begin
        case (child_info_match_idx)
            3'd0: begin
                child_info_match_stage_id = node_info_stage4.child_info_0.stage_id;
                child_info_match_node_addr = node_info_stage4.child_info_0.node_addr;
            end
            3'd1: begin
                child_info_match_stage_id = node_info_stage4.child_info_1.stage_id;
                child_info_match_node_addr = node_info_stage4.child_info_1.node_addr;
            end
            3'd2: begin
                child_info_match_stage_id = node_info_stage4.child_info_2.stage_id;
                child_info_match_node_addr = node_info_stage4.child_info_2.node_addr;
            end
            3'd3: begin
                child_info_match_stage_id = node_info_stage4.child_info_3.stage_id;
                child_info_match_node_addr = node_info_stage4.child_info_3.node_addr;
            end
            3'd4: begin
                child_info_match_stage_id = node_info_stage4.child_info_4.stage_id;
                child_info_match_node_addr = node_info_stage4.child_info_4.node_addr;
            end
            3'd5: begin
                child_info_match_stage_id = node_info_stage4.child_info_5.stage_id;
                child_info_match_node_addr = node_info_stage4.child_info_5.node_addr;
            end
            default: begin
                child_info_match_stage_id = 4'h0;
                child_info_match_node_addr = 22'h0;
            end
        endcase
    end
    
    // Type3 specific: Check bitmap[ip6_stage4] (using stage4 registered data)
    wire type3_bitmap_hit;  // bitmap[ip6_stage4]
    assign type3_bitmap_hit = node_info_stage4.child_bitmap[ip6_stage4];
    
    // ============================================================================
    // Type4/5 Matching Logic: Calculated in stage3->stage4 using registered data
    // Results are stored in type45_match_found_stage4, type45_best_match_idx_stage4, 
    // and type45_final_nexthop_stage4 registers
    // This breaks the timing path from BRAM dout by using node_info_stage3 (registered)
    // ============================================================================
    
    // ============================================================================
    // Stage 4 Output Logic: Process based on node type
    // ============================================================================
    // Updated to use stage4 registered data for proper timing alignment with type45_final_nexthop_stage4
    // If stage_id_in_stage4 != STAGE_ID, pass through all data without any processing
    always_ff @(posedge clk) begin
        // Pass through valid signal
        out_valid <= valid_stage4;
        
        if (valid_stage4) begin
            out_ip <= ip_stage4;
            
            // Check if this stage is active
            if (stage_id_in_stage4 == STAGE_ID) begin
                // This stage is active, process the data based on node type
                // When stage_id == STAGE_ID:
                // - If child lookup fails: nexthop and final_result will be generated in current stage
                // - If child lookup succeeds: nexthop and final_result should be cleared (will be generated in later stages)
                case (node_info_stage4.node_type)
                    3'd1, 3'd2: begin // Type 1 or Type 2
                        out_bmp <= node_info_stage4.bmp;
                        
                        if (child_info_match_found) begin
                            // Match found: lookup continues, clear nexthop and final_result (will be generated in later stages)
                            out_stage_id <= child_info_match_stage_id;
                            out_node_addr <= child_info_match_node_addr;
                            out_nexthop_bitmap_ptr <= 16'h0;
                            out_nexthop_ptr <= 22'h0;
                            out_final_result <= 9'h0;
                        end else begin
                            // No match: lookup ends, nexthop and final_result will be generated in current stage
                            // Keep nexthop information for nexthop_lookup
                            // Use pre-extracted values from stage4 (moved to break timing path)
                            out_stage_id <= STAGE_ID;  // Lock stage_id
                            out_node_addr <= node_addr_in_stage4;  // Keep current node_addr
                            out_nexthop_bitmap_ptr <= nexthop_bitmap_ptr_stage4;
                            out_nexthop_ptr <= nexthop_ptr_stage4;
                            out_final_result <= 9'h0;  // Will be generated by nexthop_lookup
                        end
                    end
                    3'd3: begin // Type 3
                        out_bmp <= node_info_stage4.bmp;
                        
                        if (child_info_match_found) begin
                            // Match with child_info: lookup continues, clear nexthop and final_result
                            out_stage_id <= child_info_match_stage_id;
                            out_node_addr <= child_info_match_node_addr;
                            out_nexthop_bitmap_ptr <= 16'h0;
                            out_nexthop_ptr <= 22'h0;
                            out_final_result <= 9'h0;
                        end else if (type3_bitmap_hit) begin
                            // No child_info match but bitmap[ip6] is 1: lookup continues, clear nexthop and final_result
                            out_stage_id <= node_info_stage4.child_stage_id;
                            out_node_addr <= child_addr;  // child_ptr + popcount_result
                            out_nexthop_bitmap_ptr <= 16'h0;
                            out_nexthop_ptr <= 22'h0;
                            out_final_result <= 9'h0;
                        end else begin
                            // Both match failed: lookup ends, nexthop and final_result will be generated in current stage
                            // Keep nexthop information for nexthop_lookup
                            // Use pre-extracted values from stage4 (moved to break timing path)
                            out_stage_id <= STAGE_ID;  // Lock stage_id
                            out_node_addr <= node_addr_in_stage4;  // Keep current node_addr
                            out_nexthop_bitmap_ptr <= nexthop_bitmap_ptr_stage4;
                            out_nexthop_ptr <= nexthop_ptr_stage4;
                            out_final_result <= 9'h0;  // Will be generated by nexthop_lookup
                        end
                    end
                    3'd4, 3'd5: begin // Type 4 or Type 5
                        out_bmp <= node_info_stage4.bmp;
                        out_stage_id <= STAGE_ID;  // Lock stage_id (lookup ends here)
                        out_node_addr <= node_addr_in_stage4;  // Keep current node_addr
                        out_nexthop_bitmap_ptr <= 16'h0;  // Not used for Type4/5
                        out_nexthop_ptr <= 22'h0;  // Not used for Type4/5
                        
                        // Use pre-calculated results from stage4 (calculated from stage3 registered data)
                        if (type45_match_found_stage4) begin
                            // Match found: final_result generated in current stage
                            out_final_result <= {1'b1, type45_final_nexthop_stage4};
                        end else begin
                            // Match failed: final_result generated in current stage using bmp
                            out_final_result <= {1'b1, node_info_stage4.bmp[7:0]};
                        end
                    end
                    default: begin // Unknown node type, clear nexthop info
                        out_stage_id <= stage_id_in_stage4;
                        out_node_addr <= node_addr_in_stage4;
                        out_nexthop_bitmap_ptr <= 16'h0;
                        out_nexthop_ptr <= 22'h0;
                        out_bmp <= bmp_in_stage4;
                        out_final_result <= 9'h0;
                    end
                endcase
            end else begin
                // Not this stage's turn, pass through data without modification
                out_stage_id <= stage_id_in_stage4;
                out_node_addr <= node_addr_in_stage4;
                out_nexthop_bitmap_ptr <= nexthop_bitmap_ptr_in_stage4;
                out_nexthop_ptr <= nexthop_ptr_in_stage4;
                out_bmp <= bmp_in_stage4;
                out_final_result <= final_result_in_stage4;
            end
        end
    end

endmodule
