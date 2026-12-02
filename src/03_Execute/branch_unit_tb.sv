import rv32i_pkg::*;

module branch_unit_tb;

  // DUT inputs
  logic [31:0] d1;
  logic [31:0] d2;
  logic [2:0]  compare_type;
  logic        branch;
  logic        jump;

  // DUT output
  logic        pc_src;

  // Instantiate DUT
  branch_unit dut (
    .d1           (d1),
    .d2           (d2),
    .compare_type (compare_type),
    .branch       (branch),
    .jump         (jump),
    .pc_src       (pc_src)
  );

  int pass_count = 0;
  int fail_count = 0;

  task automatic run_case(
    input string       name,
    input logic [31:0] t_d1,
    input logic [31:0] t_d2,
    input logic [2:0]  t_cmp,
    input logic        t_branch,
    input logic        t_jump,
    input logic        expected
  );
    d1           = t_d1;
    d2           = t_d2;
    compare_type = t_cmp;
    branch       = t_branch;
    jump         = t_jump;
    #1;

    if (pc_src === expected) begin
      pass_count++;
      $display("[PASS] %s", name);
    end else begin
      fail_count++;
      $display("[FAIL] %s", name);
      $display("       d1=0x%08h d2=0x%08h cmp=%b branch=%b jump=%b -> expected=%b, actual=%b",
               d1, d2, compare_type, branch, jump, expected, pc_src);
    end
  endtask

  initial begin
    $dumpfile("branch_unit.vcd");
    $dumpvars(0, branch_unit_tb);

    // 1. control gating (non-branch, non-jump instructions)
    run_case("Non-branch/non-jump with equal operands (BEQ)",
             32'd42, 32'd42, BEQ, 1'b0, 1'b0, 1'b0);
    run_case("Non-branch/non-jump with unequal operands (BNE)",
             32'd10, 32'd20, BNE, 1'b0, 1'b0, 1'b0);

    // 2. unconditional jumps (JAL / JALR)
    run_case("Unconditional jump overrides false branch condition",
             32'd10, 32'd20, BEQ, 1'b0, 1'b1, 1'b1);
    run_case("Unconditional jump with unused compare_type",
             32'd0, 32'd0, 3'b010, 1'b0, 1'b1, 1'b1);

    // 3. BEQ (3'b000)
    run_case("BEQ taken: equal positive values",
             32'd100, 32'd100, BEQ, 1'b1, 1'b0, 1'b1);
    run_case("BEQ taken: equal negative values (-1 == -1)",
             32'hFFFF_FFFF, 32'hFFFF_FFFF, BEQ, 1'b1, 1'b0, 1'b1);
    run_case("BEQ not taken: unequal values",
             32'd100, 32'd101, BEQ, 1'b1, 1'b0, 1'b0);
    run_case("BEQ not taken: MSB differs (0x80000000 vs 0x00000000)",
             32'h8000_0000, 32'h0000_0000, BEQ, 1'b1, 1'b0, 1'b0);

    // 4. BNE (3'b001)
    run_case("BNE taken: unequal values",
             32'd7, 32'd8, BNE, 1'b1, 1'b0, 1'b1);
    run_case("BNE not taken: equal values",
             32'hDEAD_BEEF, 32'hDEAD_BEEF, BNE, 1'b1, 1'b0, 1'b0);

    // 5. BLT (3'b100 - signed)
    run_case("BLT taken: positive < positive (5 < 10)",
             32'd5, 32'd10, BLT, 1'b1, 1'b0, 1'b1);
    run_case("BLT not taken: equal (5 < 5)",
             32'd5, 32'd5, BLT, 1'b1, 1'b0, 1'b0);
    run_case("BLT taken: negative < positive (-1 < 0)",
             32'hFFFF_FFFF, 32'd0, BLT, 1'b1, 1'b0, 1'b1);
    run_case("BLT not taken: positive < negative (0 < -1)",
             32'd0, 32'hFFFF_FFFF, BLT, 1'b1, 1'b0, 1'b0);
    run_case("BLT taken: negative < negative (-10 < -5)",
             32'hFFFF_FFF6, 32'hFFFF_FFFB, BLT, 1'b1, 1'b0, 1'b1);
    run_case("BLT taken: INT_MIN < INT_MAX",
             32'h8000_0000, 32'h7FFF_FFFF, BLT, 1'b1, 1'b0, 1'b1);

    // 6. BGE (3'b101 - signed)
    run_case("BGE taken: positive > positive (10 >= 5)",
             32'd10, 32'd5, BGE, 1'b1, 1'b0, 1'b1);
    run_case("BGE taken: equal negative (-5 >= -5)",
             32'hFFFF_FFFB, 32'hFFFF_FFFB, BGE, 1'b1, 1'b0, 1'b1);
    run_case("BGE not taken: negative >= positive (-1 >= 0)",
             32'hFFFF_FFFF, 32'd0, BGE, 1'b1, 1'b0, 1'b0);
    run_case("BGE taken: INT_MAX >= INT_MIN",
             32'h7FFF_FFFF, 32'h8000_0000, BGE, 1'b1, 1'b0, 1'b1);

    // 7. BLTU (3'b110 - unsigned)
    run_case("BLTU taken: small < large (5 < 10)",
             32'd5, 32'd10, BLTU, 1'b1, 1'b0, 1'b1);
    run_case("BLTU not taken: equal (5 < 5)",
             32'd5, 32'd5, BLTU, 1'b1, 1'b0, 1'b0);
    run_case("BLTU taken: 0 < 0xFFFFFFFF (unsigned)",
             32'd0, 32'hFFFF_FFFF, BLTU, 1'b1, 1'b0, 1'b1);
    run_case("BLTU not taken: 0xFFFFFFFF < 0 (unsigned)",
             32'hFFFF_FFFF, 32'd0, BLTU, 1'b1, 1'b0, 1'b0);
    run_case("BLTU taken: 0x7FFFFFFF < 0x80000000 (unsigned)",
             32'h7FFF_FFFF, 32'h8000_0000, BLTU, 1'b1, 1'b0, 1'b1);

    // 8. BGEU (3'b111 - unsigned)
    run_case("BGEU taken: 0xFFFFFFFF >= 0 (unsigned)",
             32'hFFFF_FFFF, 32'd0, BGEU, 1'b1, 1'b0, 1'b1);
    run_case("BGEU taken: equal boundary (0x80000000 >= 0x80000000)",
             32'h8000_0000, 32'h8000_0000, BGEU, 1'b1, 1'b0, 1'b1);
    run_case("BGEU not taken: 0 >= 0xFFFFFFFF (unsigned)",
             32'd0, 32'hFFFF_FFFF, BGEU, 1'b1, 1'b0, 1'b0);
    run_case("BGEU not taken: 0x7FFFFFFF >= 0x80000000 (unsigned)",
             32'h7FFF_FFFF, 32'h8000_0000, BGEU, 1'b1, 1'b0, 1'b0);

    // 9. illegal/default compare_type codes
    run_case("Default branch false on unused compare_type 3'b010",
             32'd0, 32'd0, 3'b010, 1'b1, 1'b0, 1'b0);
    run_case("Default branch false on unused compare_type 3'b011",
             32'd0, 32'd1, 3'b011, 1'b1, 1'b0, 1'b0);

    $display("--------------------------------------------------");
    $display("Summary: %0d passed, %0d failed", pass_count, fail_count);
    $display("--------------------------------------------------");

    if (fail_count != 0) $fatal(1, "branch_unit testbench FAILED.");
    $finish;
  end

endmodule
