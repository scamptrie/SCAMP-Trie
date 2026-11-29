`timescale 1ns / 1ps

// Top module: IPv6 forwarding lookup pipeline
// Step 1: Hash lookup
// Steps 2-12: Node lookup (11 steps)
// Nexthop lookup: Final nexthop calculation (3-cycle internal pipeline)
module route(
    input clk,
    input valid,
    input [127:0] ip,
    output [7:0] nexthop,
    output nexthop_valid
);

    // BRAM parameters
    // Hash BRAM
    parameter HASH_BRAM_DEPTH = 4096;  // Hash BRAM depth
    
    // 11-step node BRAM parameters (array for easier maintenance)
    // Each element corresponds to one pipeline step (Step 2-12)
    // parameter integer NODE_BRAM_DEPTH [0:10] = '{ // Node BRAM depth for each step (Step 2-12)
    //     53568,  // Stage0, step12
    //     71934,  // Stage1, step11
    //     71423,  // Stage2, step10
    //     19132,  // Stage3, step9
    //     35712,  // Stage4, step8
    //     3827,  // Stage5, step7
    //     2806,  // Stage6, step6
    //     2806,  // Stage7, step5
    //     2806,  // Stage8, step4
    //     2806,  // Stage9, step3
    //     2806  // Stage10, step2
    // };
    // rrc00: 26400	35451	35200	9429	17600	1886	1383	1383	1383	1383	1383
    // 50w: 53568	71934	71423	19132	35712	3827	2806	2806	2806	2806	2806
    // 60w: 64281	86320	85708	22958	42854	4592	3368	3368	3368	3368	3368
    // 70w: 74995	100707	99993	26784	49997	5357	3929	3929	3929	3929	3929
    parameter integer NODE_BRAM_DEPTH [0:10] = '{ // Node BRAM depth for each step (Step 2-12)
        26400,  // Stage0, step12
        35451,  // Stage1, step11
        35200,  // Stage2, step10
        9429,  // Stage3, step9
        17600,  // Stage4, step8
        1886,  // Stage5, step7
        1383,  // Stage6, step6
        1383,  // Stage7, step5
        1383,  // Stage8, step4
        1383,  // Stage9, step3
        1383  // Stage10, step2
    };


    
    // Nexthop BRAM parameters
    parameter NEXTHOP_BITMAP_BRAM_DEPTH = 3100;  // Nexthop bitmap BRAM depth
    parameter NEXTHOP_PTR_BRAM_DEPTH = 100;   // Nexthop pointer BRAM depth
    
    
    // Pipeline step signals
    // Step 1 outputs
    wire step1_valid;
    wire [63:0] step1_ip;  // 64-bit IP after hash lookup
    wire [21:0] step1_node_addr;
    wire [3:0] step1_stage_id;
    
    // Step 2-12 intermediate signals (11 steps)
    // Using unpacked arrays for better maintainability
    localparam NUM_NODE_STAGES = 11;
    wire [NUM_NODE_STAGES-1:0] step_valid;
    wire [63:0] step_ip [NUM_NODE_STAGES-1:0];  // 64-bit IP in pipeline
    wire [3:0] step_stage_id [NUM_NODE_STAGES-1:0];
    wire [21:0] step_node_addr [NUM_NODE_STAGES-1:0];
    wire [15:0] step_nexthop_bitmap_ptr [NUM_NODE_STAGES-1:0];
    wire [21:0] step_nexthop_ptr [NUM_NODE_STAGES-1:0];
    wire [21:0] step_bmp [NUM_NODE_STAGES-1:0];
    wire [8:0] step_final_result [NUM_NODE_STAGES-1:0];
    wire [21:0] step_bram_addr [NUM_NODE_STAGES-1:0];
    wire [255:0] step_node_data [NUM_NODE_STAGES-1:0];
    
    // BRAM data (11 steps)
    wire [255:0] node_bram_data [NUM_NODE_STAGES-1:0];
    
    // Nexthop lookup signals (unified step, no longer step13/step14 distinction)
    wire nexthop_lookup_valid;
    wire [15:0] nexthop_lookup_bram_nh_bitmap_addr;
    wire [21:0] nexthop_lookup_bram_nexthop_addr;
    wire [63:0] nexthop_lookup_bram_nh_bitmap_data;
    wire [7:0] nexthop_lookup_bram_nexthop_data;
    
    wire nexthop_lookup_out_valid;
    wire [7:0] nexthop_lookup_nexthop;
    
    // Hash table BRAMs
    wire [11:0] hash64_addr, hash18_addr;
    wire [26:0] hash64_data, hash18_data;
    
    bram_hash #(.DEPTH(HASH_BRAM_DEPTH)) hash64_bram (
        .clk(clk),
        .addr(hash64_addr),
        .dout(hash64_data)
    );
    
    bram_hash #(.DEPTH(HASH_BRAM_DEPTH)) hash18_bram (
        .clk(clk),
        .addr(hash18_addr),
        .dout(hash18_data)
    );
    
    // Step 1: Hash lookup
    hash_lookup step1 (
        .clk(clk),
        .valid(valid),
        .ip(ip),
        .hash64_data(hash64_data),
        .hash18_data(hash18_data),
        .out_valid(step1_valid),
        .out_ip(step1_ip),
        .out_node_addr(step1_node_addr),
        .out_stage_id(step1_stage_id),
        .hash64_addr(hash64_addr),
        .hash18_addr(hash18_addr)
    );
    
    // 11-step node BRAM instances (one for each step)
    // Using generate for loop with parameter array for easier maintenance
    genvar bram_idx;
    generate
        for (bram_idx = 0; bram_idx < NUM_NODE_STAGES; bram_idx = bram_idx + 1) begin : gen_node_brams
            bram_node #(.DEPTH(NODE_BRAM_DEPTH[bram_idx])) node_bram_inst (
                .clk(clk),
                .addr(step_bram_addr[bram_idx]),
                .dout(node_bram_data[bram_idx])
            );
        end
    endgenerate
    
    // Connect node BRAM data to corresponding pipeline steps
    genvar data_idx;
    generate
        for (data_idx = 0; data_idx < NUM_NODE_STAGES; data_idx = data_idx + 1) begin : gen_node_data_dist
            assign step_node_data[data_idx] = node_bram_data[data_idx];
        end
    endgenerate
    
    // Step 2-12: Node lookup steps (generated using for loop)
    // Step 2 input from step 1, steps 3-12 input from previous step
    // Note: step_idx=0 corresponds to STAGE_ID=10 (first lookup, extracts [63:58])
    //       step_idx=10 corresponds to STAGE_ID=0 (last lookup, extracts [3:0] with padding)
    genvar step_idx;
    generate
        // First node lookup step (step 2) - input from hash lookup step
        // STAGE_ID = 10 (first lookup step)
        node_lookup_stage #(.STAGE_ID(10)) node_step_0 (
            .clk(clk),
            .valid(step1_valid),
            .ip(step1_ip),
            .stage_id_in(step1_stage_id),
            .node_addr_in(step1_node_addr),
            .nexthop_bitmap_ptr_in(16'h0),
            .nexthop_ptr_in(22'h0),
            .bmp_in(22'h0),
            .final_result_in(9'h0),
            .node_data(step_node_data[0]),
            .out_valid(step_valid[0]),
            .out_ip(step_ip[0]),
            .out_stage_id(step_stage_id[0]),
            .out_node_addr(step_node_addr[0]),
            .out_nexthop_bitmap_ptr(step_nexthop_bitmap_ptr[0]),
            .out_nexthop_ptr(step_nexthop_ptr[0]),
            .out_bmp(step_bmp[0]),
            .out_final_result(step_final_result[0]),
            .bram_addr(step_bram_addr[0])
        );
        
        // Remaining node lookup steps (steps 3-12) - input from previous step
        // STAGE_ID = 10 - step_idx (decreases from 9 to 0)
        for (step_idx = 1; step_idx < NUM_NODE_STAGES; step_idx = step_idx + 1) begin : gen_node_steps
            node_lookup_stage #(.STAGE_ID(10 - step_idx)) node_step_inst (
                .clk(clk),
                .valid(step_valid[step_idx-1]),
                .ip(step_ip[step_idx-1]),
                .stage_id_in(step_stage_id[step_idx-1]),
                .node_addr_in(step_node_addr[step_idx-1]),
                .nexthop_bitmap_ptr_in(step_nexthop_bitmap_ptr[step_idx-1]),
                .nexthop_ptr_in(step_nexthop_ptr[step_idx-1]),
                .bmp_in(step_bmp[step_idx-1]),
                .final_result_in(step_final_result[step_idx-1]),
                .node_data(step_node_data[step_idx]),
                .out_valid(step_valid[step_idx]),
                .out_ip(step_ip[step_idx]),
                .out_stage_id(step_stage_id[step_idx]),
                .out_node_addr(step_node_addr[step_idx]),
                .out_nexthop_bitmap_ptr(step_nexthop_bitmap_ptr[step_idx]),
                .out_nexthop_ptr(step_nexthop_ptr[step_idx]),
                .out_bmp(step_bmp[step_idx]),
                .out_final_result(step_final_result[step_idx]),
                .bram_addr(step_bram_addr[step_idx])
            );
        end
    endgenerate
    
    // Nexthop bitmap BRAM (bram_nh_bitmap)
    bram_nh_bitmap #(
        .DEPTH(NEXTHOP_BITMAP_BRAM_DEPTH)
    ) nexthop_bitmap_bram (
        .clk(clk),
        .addr(nexthop_lookup_bram_nh_bitmap_addr),
        .dout(nexthop_lookup_bram_nh_bitmap_data)
    );
    
    // Nexthop BRAM (bram_nexthop)
    bram_nexthop #(
        .DEPTH(NEXTHOP_PTR_BRAM_DEPTH)
    ) nexthop_bram (
        .clk(clk),
        .addr(nexthop_lookup_bram_nexthop_addr),
        .dout(nexthop_lookup_bram_nexthop_data)
    );
    
    // Nexthop lookup (unified step, replaces previous step13/step14)
    // Input from last node lookup step (step 12, index NUM_NODE_STAGES-1)
    nexthop_lookup nexthop_lookup_inst (
        .clk(clk),
        .valid(step_valid[NUM_NODE_STAGES-1]),
        .ip(step_ip[NUM_NODE_STAGES-1]),
        .stage_id(step_stage_id[NUM_NODE_STAGES-1]),
        .nexthop_bitmap_ptr(step_nexthop_bitmap_ptr[NUM_NODE_STAGES-1]),
        .nexthop_ptr(step_nexthop_ptr[NUM_NODE_STAGES-1]),
        .bmp(step_bmp[NUM_NODE_STAGES-1]),
        .final_result(step_final_result[NUM_NODE_STAGES-1]),
        .bram_nh_bitmap_data(nexthop_lookup_bram_nh_bitmap_data),
        .bram_nexthop_data(nexthop_lookup_bram_nexthop_data),
        .out_valid(nexthop_lookup_out_valid),
        .nexthop(nexthop_lookup_nexthop),
        .bram_nh_bitmap_addr(nexthop_lookup_bram_nh_bitmap_addr),
        .bram_nexthop_addr(nexthop_lookup_bram_nexthop_addr)
    );
    
    // Output
    assign nexthop = nexthop_lookup_nexthop;
    assign nexthop_valid = nexthop_lookup_out_valid;

endmodule
