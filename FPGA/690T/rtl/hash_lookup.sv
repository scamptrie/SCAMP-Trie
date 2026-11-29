`timescale 1ns / 1ps

// Hash lookup module (Stage 1)
// Three-stage internal pipeline:
// - Stage 1: Calculate two hash indices from input IP and valid, send to BRAM
// - Stage 2: Wait for BRAM read results (BRAM has 1-cycle latency)
// - Stage 3: Calculate final output (out_node_addr, etc.) based on BRAM results
// Performs two-level hash lookup:
// - Level 1 (hash64): Use high 64 bits of IP [127:64] (all valid), map to 12-bit address (higher priority)
// - Level 2 (hash18): If Level 1 misses, use high 18 bits of IP [127:110] padded with 46 zeros, map to 12-bit address (lower priority)
// - If both miss, use default address
module hash_lookup (
    input clk,
    input valid,
    input [127:0] ip,
    
    // Hash table BRAMs
    // Hash64 table: 4096 entries, each entry contains [hit(1), addr(22), stageID(4)]
    // Hash18 table: 4096 entries, each entry contains [hit(1), addr(22), stageID(4)]
    input [26:0] hash64_data,  // {hit, addr, stageID} from hash64 BRAM (higher priority)
    input [26:0] hash18_data,  // {hit, addr, stageID} from hash18 BRAM (lower priority)
    
    output reg out_valid,
    output reg [63:0] out_ip,  // 64-bit IP after hash lookup
    output reg [21:0] out_node_addr,  // Root node address
    output reg [3:0] out_stage_id,    // Initial stage ID (usually 0)
    
    // BRAM read addresses
    output reg [11:0] hash64_addr,
    output reg [11:0] hash18_addr
);

    // Hash function for hash64: Use high 64 bits of IP (all valid), map to 12-bit
    // Using rotation and XOR for better distribution
    // Higher priority hash lookup
    wire [63:0] hash64_input;
    assign hash64_input = ip[127:64];  // High 64 bits of IP, all valid
    wire [63:0] hash64_mix1;
    wire [63:0] hash64_mix2;
    assign hash64_mix1 = hash64_input ^ {hash64_input[15:0], hash64_input[63:16]};  // Left rotate 16 bits then XOR
    assign hash64_mix2 = hash64_mix1 ^ {hash64_mix1[31:0], hash64_mix1[63:32]};  // Left rotate 32 bits then XOR
    wire [11:0] hash64_index;
    assign hash64_index = hash64_mix2[11:0] ^ hash64_mix2[23:12] ^ hash64_mix2[35:24] ^ hash64_mix2[47:36] ^ hash64_mix2[59:48];
    
    // Hash function for hash18: Use high 18 bits of IP [127:110], pad with 46 zeros, map to 12-bit
    // Lower priority hash lookup
    wire [63:0] hash18_input;
    assign hash18_input = {ip[127:110], 46'b0};  // High 18 bits of IP [127:110], rest are 0
    wire [63:0] hash18_mix1;
    wire [63:0] hash18_mix2;
    assign hash18_mix1 = hash18_input ^ {hash18_input[15:0], hash18_input[63:16]};  // Left rotate 16 bits then XOR
    assign hash18_mix2 = hash18_mix1 ^ {hash18_mix1[31:0], hash18_mix1[63:32]};  // Left rotate 32 bits then XOR
    wire [11:0] hash18_index;
    assign hash18_index = hash18_mix2[11:0] ^ hash18_mix2[23:12] ^ hash18_mix2[35:24] ^ hash18_mix2[47:36] ^ hash18_mix2[59:48];
    
    // 3-stage pipeline registers
    // Stage 1: Calculate hash indices and request BRAM reads
    reg valid_stage1;
    reg [127:0] ip_stage1;
    
    // Stage 2: Wait for BRAM read results (BRAM has 1-cycle latency)
    reg valid_stage2;
    reg [127:0] ip_stage2;
    
    // Stage 3: Calculate final output based on BRAM results
    
    // Stage 1: Calculate hash indices and request BRAM reads
    always_ff @(posedge clk) begin
        valid_stage1 <= valid;
        if (valid) begin
            ip_stage1 <= ip;
            hash64_addr <= hash64_index;
            hash18_addr <= hash18_index;
        end
    end
    
    // Stage 2: Pipeline register for BRAM latency
    always_ff @(posedge clk) begin
        valid_stage2 <= valid_stage1;
        if (valid_stage1) begin
            ip_stage2 <= ip_stage1;
        end
    end
    
    // Stage 3: Calculate final output based on BRAM results
    // Both hash tables are checked in parallel, priority: hash64 > hash18 > default
    // Data format: [hit(1), node_addr(22), stageID(4)]
    // Output IP is 64-bit: 
    // - hash64_hit: low 64 bits of IP (ip[63:0])
    // - hash18_hit: ip[109:64] with 18 trailing 0s ({ip[109:64], 18'b0})
    // - otherwise: highest 18 bits with trailing 0s ({ip[127:110], 46'b0})
    always_ff @(posedge clk) begin
        out_valid <= valid_stage2;
        if (valid_stage2) begin
            // Check both hash tables in parallel, hash64 has priority
            if (hash64_data[26]) begin  // hash64_hit
                out_ip <= ip_stage2[63:0];  // Low 64 bits of IP
                out_node_addr <= hash64_data[25:4];  // Extract 22-bit node_addr
                out_stage_id <= hash64_data[3:0];    // Extract 4-bit stageID
            end
            // hash18 is checked simultaneously, only used if hash64 misses
            else if (hash18_data[26]) begin  // hash18_hit
                out_ip <= {ip_stage2[109:64], 18'b0};  // ip[109:64] with 18 trailing 0s
                out_node_addr <= hash18_data[25:4];  // Extract 22-bit node_addr
                out_stage_id <= hash18_data[3:0];    // Extract 4-bit stageID
            end
            // Use default address (0) if both miss
            else begin
                out_ip <= {ip_stage2[127:110], 46'b0};  // Highest 18 bits with trailing 0s
                out_node_addr <= 0; // TODO: 针对数据集暂且硬写入
                out_stage_id <= 0; // TODO: 针对数据集暂且硬写入
            end
        end else begin
            out_valid <= 1'b0;
        end
    end

endmodule

