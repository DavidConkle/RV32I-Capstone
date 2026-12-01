/*
* Module: L1_data_cache
*
* Direct-mapped data cache for the RV32I CPU. This cache is designed to interface with a memory module and provide fast access to data for the CPU. It supports read and write operations, and implements a simple write-back policy with dirty bits.
* Capacity: 1024 bytes
* Block size: 16 bytes, or four 32-bit words.
* 
* Write-back policy: stores update the cache and mark the line dirty, and only write back to memory when the line is evicted.
* Write-allocate: a store miss fetches the line from memory into the cache, then updates the cache line.
* 
* States: IDLE, WRITEBACK, REFILL.
* 
* Parameters:
*   - CACHE_SIZE : Total capacity of the cache in bytes (default: 1024 bytes).
*   - BLOCK_SIZE : Size of each cache line/block in bytes (default: 16 bytes).
*   - BLOCK_BITS : Width of the block data bus in bits (derived: BLOCK_SIZE * 8), important for Memory bus width.
*
* Interfaces:
*   - CPU Side    :  Accepts load/store requests, addresses, and data from the CPU. Outputs data to the CPU and a single-cycle hit flag (`cache_hit`).
*                 
*   - Memory Side : Requests full cache lines from memory on misses, and writes back dirty lines to memory on eviction. Uses mem_ready to indicate when the memory has completed the request.
*
* Author: Ikram Abdalla
*/

module l1_data_cache #(
    parameter int CACHE_SIZE = 1024, // Cache size in bytes
    parameter int BLOCK_SIZE = 16,   // Block size in bytes
    parameter int BLOCK_BITS = BLOCK_SIZE * 8 // Block size in bits

)(
    //Clk and reset(active low)
    input logic clk,
    input logic rst_n,

    //CPU interface
    input logic        mem_access,      // CPU requests a load or store (There is a load or store to handle)
    input logic        cpu_write,       // 1 = store, 0 = load when mem_access is high  (which operation)
    input logic [31:0] cpu_addr,        // Address from CPU -> split into tag, index, offset  (where)
    input logic [31:0] cpu_wdata,       // Data to write to cache  (what value should i store)
    input logic [2:0]  funct3,          // selects byte, half-word, or word for load/store  (how much should i store: 1 byte, 2 bytes, or 4 bytes)

    output logic [31:0] cpu_rdata,      // Data read from cache to CPU (here is the word you requested from the load request)
    output logic        cache_hit,      // Cache hit signal  (I have the requested line available)


    //Memory interface
    output logic mem_req,           // Cache requests a block from memory (refill or write-back)
    output logic mem_write,         // 1 = write to memory (write-back), 0 = read from memory (refill)
    output logic [31:0] mem_addr,   // Starting byte address of the block to read/write from/to memory
    output logic [BLOCK_BITS-1:0] mem_wdata, // Evicted cache line to write back to memory (if dirty)
    input logic [BLOCK_BITS-1:0] mem_data,    // data to replace the cache line on a miss (refill)
    input logic mem_ready           // Memory completed the request (refill or write-back)
);

    //Parameters for cache configuration
    localparam int NUM_BLOCKS = CACHE_SIZE / BLOCK_SIZE;     // Number of blocks in cache
    localparam int WORDS_PER_BLOCK = BLOCK_SIZE / 4;         // Number of words per block (4 is number of bytes in a word)
    localparam int INDEX_BITS = $clog2(NUM_BLOCKS);          // Number of index bits
    localparam int OFFSET_BITS = $clog2(BLOCK_SIZE);         // Number of offset bits
    localparam int TAG_BITS = 32 - INDEX_BITS - OFFSET_BITS; // Number of tag bits


    //Address slicing
    logic [TAG_BITS-1:0] tag; 
    logic [INDEX_BITS-1:0] index;
    logic [OFFSET_BITS-1:0] offset;

    assign tag = cpu_addr[31:32-TAG_BITS];
    assign index = cpu_addr[31-TAG_BITS:OFFSET_BITS];
    assign offset = cpu_addr[OFFSET_BITS-1:0];

    //Cache memory
    logic [NUM_BLOCKS-1:0] valid;                // Valid bits for each block
    logic [NUM_BLOCKS-1:0] dirty;                // Dirty bits for each block, used for write-back policy
    logic [TAG_BITS-1:0] tags [NUM_BLOCKS-1:0];  // Tag storage for each block
    logic [BLOCK_BITS-1:0] data [NUM_BLOCKS];    // Data storage for each block
    


    // State machine for miss handling
    typedef enum logic [1:0] {
        IDLE = 2'b00,
        REFILL = 2'b01,
        WRITEBACK = 2'b10
        } state_t;

    state_t state;
    logic [TAG_BITS-1:0] miss_tag;       // Tag of the block that caused a miss
    logic [INDEX_BITS-1:0] miss_index;   // Index of the block that caused a miss
   
    // HIT 
    logic tag_match;
    assign tag_match = (valid[index] && (tags[index] == tag));  // check valid bit too not just index/row?
    assign cache_hit = mem_access && (state == IDLE) && tag_match;           // Makes sure cache isn't trying to get memory data when it is a hit
    assign cpu_rdata = (cache_hit) ? data[index][offset[OFFSET_BITS-1:2]*32 +: 32]: 32'b0; // cache hit 
    
    // Memory outputs/requests
    assign mem_req = (state == REFILL) || (state == WRITEBACK);    // Request memory if in REFILL or WRITEBACK state
    assign mem_write = (state == WRITEBACK);                  // Write back to memory if in WRITEBACK state

    // Memory address for refill or write back
    always_comb begin
        if (state == WRITEBACK) begin
            mem_addr = {tags[miss_index], miss_index, {OFFSET_BITS{1'B0}}}; // Address of the block to write back
        end else begin
            mem_addr = {miss_tag, miss_index, {OFFSET_BITS{1'B0}}};        // Address of the block to refill
        end
    end
    
    // Data to write back to memory if dirty
    assign mem_wdata = data[miss_index]; 
    
    // Data/tag arrays: no reset, so they can map to memory, valid bit will be controlled by state machine
    always_ff @(posedge clk) begin
        if(rst_n) begin
        if (state == REFILL && mem_ready) begin
            data[miss_index] <= mem_data;
            tags[miss_index] <= miss_tag;
        end else if (cache_hit && cpu_write) begin
            // Update the selected bytes on a store hit 
            case(funct3)
                3'b000: begin // SB
                    data[index][offset*8 +: 8] <= cpu_wdata[7:0];
                end
                3'b001: begin // SH
                    data[index][offset*8 +: 16] <= cpu_wdata[15:0];
                end
                3'b010: begin // SW
                    data[index][offset*8 +: 32] <= cpu_wdata;
                end
                default: begin
                    // no update
                end
            endcase
        end 
      end
    end
 
    // Control: state and valid bits only
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= IDLE;
            valid <= '0;
            dirty <= '0;
        end else begin
            case (state)
                IDLE: begin
                    if (mem_access && tag_match && cpu_write) begin 
                        dirty[index] <= 1'b1;       // Mark the block as dirty on a write hit
                    end 

                    if (mem_access && !tag_match) begin 
                        // Keep track of the tag and index for the miss
                         miss_tag <= tag;
                         miss_index <= index;
                        if (valid[index] && dirty[index]) begin              // Cache miss and block is dirty which requires write back before refill
                            state <= WRITEBACK;
                        end else begin                          // Cache miss and block is clean so go directly to refill
                            state <= REFILL;
                        end
                    end
                end
                REFILL: begin
                    if (mem_ready) begin                // Whole block arrived
                        valid[miss_index] <= 1'b1;
                        dirty[miss_index] <= 1'b0;     // New line is clean
                        state <= IDLE;
                    end
                end
                WRITEBACK: begin
                    if (mem_ready) begin                
                        state <= REFILL;                // After write-back, go to REFILL to get the new block
                    end
                end
                default: state <= IDLE;
            endcase
        end
    end
endmodule