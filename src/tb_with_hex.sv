module tb_hex;

  logic CLK;
  logic RST;

  rv32i_top dut (
    .CLK (CLK),
    .RST (RST)
  );

  // 10ns clock period
  initial CLK = 1'b0;
  always #5 CLK = ~CLK;

  localparam logic [31:0] NOP = 32'h0000_0013;

  int pass_count = 0;
  int fail_count = 0;

  task automatic check_reg(input int idx, input logic [31:0] expected);
    logic [31:0] actual;
    actual = dut.u_register_file.registers[idx];
    if (actual === expected) begin
      pass_count++;
      $display("[PASS] x%-2d == 0x%08h", idx, actual);
    end else begin
      fail_count++;
      $display("[FAIL] x%-2d | Expected: 0x%08h, Actual: 0x%08h", idx, expected, actual);
    end
  endtask

  task automatic check_mem_word(input int byte_addr, input logic [31:0] expected);
    logic [31:0] actual;
    // Little-endian 32-bit word reconstruction from byte-addressed data memory
    actual = {
      dut.u_data_mem.mem_array[byte_addr + 3],
      dut.u_data_mem.mem_array[byte_addr + 2],
      dut.u_data_mem.mem_array[byte_addr + 1],
      dut.u_data_mem.mem_array[byte_addr + 0]
    };
    if (actual === expected) begin
      pass_count++;
      $display("[PASS] mem[0x%02h] == 0x%08h", byte_addr, actual);
    end else begin
      fail_count++;
      $display("[FAIL] mem[0x%02h] | Expected: 0x%08h, Actual: 0x%08h", byte_addr, expected, actual);
    end
  endtask

  initial begin
    string hex_path;
    string vcd_path;

    if (!$value$plusargs("hex=%s", hex_path)) begin
      $fatal(1, "Usage: ./Vtb_hex +hex=<path/to/test.txt> [+vcd=<path/to/out.vcd>]");
    end

    if ($value$plusargs("vcd=%s", vcd_path)) begin
      $dumpfile(vcd_path);
      $dumpvars(0, tb_hex);
    end

    // 1. Pre-fill memories and registers cleanly
    for (int i = 0; i < 256; i++) begin
      dut.u_instruction_mem.instr_mem[i] = NOP;
      dut.u_data_mem.mem_array[i]        = 8'h00;
    end
    for (int i = 0; i < 32; i++) begin
      dut.u_register_file.registers[i] = 32'h0000_0000;
    end

    // 2. Load hex instructions directly (SystemVerilog ignores // comments)
    $readmemh(hex_path, dut.u_instruction_mem.instr_mem);

    // 3. Reset sequence
    RST = 1'b1;
    repeat (2) @(posedge CLK);
    @(negedge CLK);
    RST = 1'b0;

    // 4. Run long enough for all instructions + trailing NOPs to drain
    repeat (80) @(posedge CLK);

    // 5. Verify expected state for instrStoreLoad.txt
    $display("------------------------------------------------------------");
    check_reg(1,  32'h12345678);
    check_reg(2,  32'hFEDCBA98);
    check_reg(10, 32'h00000040);
    check_reg(11, 32'h12345678);
    check_reg(12, 32'hFEDCBA98);
    check_reg(13, 32'hBA985678);
    check_reg(14, 32'h78987898);
    check_reg(15, 32'h12349878);
    check_reg(16, 32'h5678BA98);
    check_reg(17, 32'hFFFFBA98);
    check_reg(18, 32'h0000BA98);
    check_reg(19, 32'hFFFFFEDC);
    check_reg(20, 32'h0000FEDC);
    check_reg(21, 32'h00005678);
    check_reg(22, 32'hFFFFFF98);
    check_reg(23, 32'h00000098);
    check_reg(24, 32'hFFFFFFBA);
    check_reg(25, 32'hFFFFFFDC);
    check_reg(26, 32'hFFFFFFFE);
    check_reg(27, 32'h000000FE);
    check_reg(28, 32'h00000078);
    check_reg(29, 32'h00000012);

    check_mem_word(32'h40, 32'h12345678);
    check_mem_word(32'h44, 32'hFEDCBA98);
    check_mem_word(32'h48, 32'hBA985678);
    check_mem_word(32'h4C, 32'h78987898);
    check_mem_word(32'h50, 32'h12349878);
    check_mem_word(32'h54, 32'h5678BA98);

    $display("------------------------------------------------------------");
    $display("Summary: %0d passed, %0d failed", pass_count, fail_count);
    $display("------------------------------------------------------------");

    if (fail_count != 0) $fatal(1, "Hex test FAILED.");
    $finish;
  end

endmodule
