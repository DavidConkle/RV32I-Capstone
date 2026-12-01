module l1_data_cache_tb (
    input logic clk,
    input logic rst_n,

    input logic        mem_access,  
    input logic        cpu_write,  
    input logic [31:0] cpu_addr,
    input logic [31:0] cpu_wdata,
    input logic [2:0]  funct3,

    input logic [127:0] mem_data,
    input logic mem_ready,

    output logic [31:0] cpu_rdata,
    output logic        cache_hit,

    output logic mem_write,
    output logic mem_req,
    output logic [31:0] mem_addr,
    output logic [127:0] mem_wdata
);

l1_data_cache u_l1_data_cache (
    .clk(clk),
    .rst_n(rst_n),

    .mem_access(mem_access),
    .cpu_write(cpu_write),
    .cpu_addr(cpu_addr),
    .cpu_wdata(cpu_wdata),
    .funct3(funct3),

    .cpu_rdata(cpu_rdata),
    .cache_hit(cache_hit),

    .mem_data(mem_data),
    .mem_ready(mem_ready),
    .mem_write(mem_write),
    .mem_req(mem_req),
    .mem_addr(mem_addr),
    .mem_wdata(mem_wdata)
);

initial begin
   $dumpfile("dump.vcd");
   $dumpvars(0, l1_data_cache_tb); 
end
    
endmodule