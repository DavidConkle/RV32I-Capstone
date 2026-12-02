module hazard_unit_tb;

  // DUT inputs
  logic       rst;
  logic [4:0] rs1_ID;
  logic [4:0] rs2_ID;
  logic       uses_rs1_ID;
  logic       uses_rs2_ID;
  logic       mem_read_EX;
  logic [4:0] rd_EX;
  logic       pc_src_EX;

  // DUT outputs
  logic       clr_pc;
  logic       en_pc;
  logic       clr_if_id;
  logic       en_n_if_id;
  logic       clr_id_ex;
  logic       en_n_id_ex;
  logic       clr_ex_m;
  logic       en_n_ex_m;
  logic       clr_m_wb;
  logic       en_n_m_wb;

  // instantiate DUT
  hazard_unit dut (
    .rst         (rst),
    .rs1_ID      (rs1_ID),
    .rs2_ID      (rs2_ID),
    .uses_rs1_ID (uses_rs1_ID),
    .uses_rs2_ID (uses_rs2_ID),
    .mem_read_EX (mem_read_EX),
    .rd_EX       (rd_EX),
    .pc_src_EX   (pc_src_EX),

    .clr_pc      (clr_pc),
    .en_pc       (en_pc),
    .clr_if_id   (clr_if_id),
    .en_n_if_id  (en_n_if_id),
    .clr_id_ex   (clr_id_ex),
    .en_n_id_ex  (en_n_id_ex),
    .clr_ex_m    (clr_ex_m),
    .en_n_ex_m   (en_n_ex_m),
    .clr_m_wb    (clr_m_wb),
    .en_n_m_wb   (en_n_m_wb)
  );

  // [9]=clr_pc, [8]=en_pc, [7]=clr_if_id, [6]=en_n_if_id, [5]=clr_id_ex,
  // [4]=en_n_id_ex, [3]=clr_ex_m, [2]=en_n_ex_m, [1]=clr_m_wb, [0]=en_n_m_wb
  logic [9:0] actual_vec;
  assign actual_vec = {
    clr_pc, en_pc,
    clr_if_id, en_n_if_id,
    clr_id_ex, en_n_id_ex,
    clr_ex_m, en_n_ex_m,
    clr_m_wb, en_n_m_wb
  };

  // Expected output patterns
  localparam logic [9:0] EXP_NORMAL      = 10'b0_1_0_0_0_0_0_0_0_0;
  localparam logic [9:0] EXP_STALL       = 10'b0_0_0_1_1_0_0_0_0_0;
  localparam logic [9:0] EXP_FLUSH       = 10'b0_1_1_0_1_0_0_0_0_0;
  localparam logic [9:0] EXP_RESET       = 10'b1_1_1_0_1_0_1_0_1_0;
  localparam logic [9:0] EXP_RESET_STALL = 10'b1_0_1_1_1_0_1_0_1_0; // CLR overrides EN in regs

  int pass_count = 0;
  int fail_count = 0;

  task automatic run_case(
    input string      name,
    input logic       t_rst,
    input logic [4:0] t_rs1_ID,
    input logic [4:0] t_rs2_ID,
    input logic       t_uses_rs1_ID,
    input logic       t_uses_rs2_ID,
    input logic       t_mem_read_EX,
    input logic [4:0] t_rd_EX,
    input logic       t_pc_src_EX,
    input logic [9:0] expected
  );
    rst         = t_rst;
    rs1_ID      = t_rs1_ID;
    rs2_ID      = t_rs2_ID;
    uses_rs1_ID = t_uses_rs1_ID;
    uses_rs2_ID = t_uses_rs2_ID;
    mem_read_EX = t_mem_read_EX;
    rd_EX       = t_rd_EX;
    pc_src_EX   = t_pc_src_EX;
    #1;

    if (actual_vec === expected) begin
      pass_count++;
      $display("[PASS] %s", name);
    end else begin
      fail_count++;
      $display("[FAIL] %s", name);
      $display("       Expected: %b", expected);
      $display("       Actual:   %b", actual_vec);
      $display("       (clr_pc=%b en_pc=%b clr_if_id=%b en_n_if_id=%b clr_id_ex=%b en_n_id_ex=%b clr_ex_m=%b en_n_ex_m=%b clr_m_wb=%b en_n_m_wb=%b)",
               clr_pc, en_pc, clr_if_id, en_n_if_id, clr_id_ex, en_n_id_ex, clr_ex_m, en_n_ex_m, clr_m_wb, en_n_m_wb);
    end
  endtask

  initial begin
    $dumpfile("hazard_unit.vcd");
    $dumpvars(0, hazard_unit_tb);

    // 1. normal execution (no hazard, no branch)
    run_case("Normal operation (no load, no branch)",
             1'b0, 5'd1, 5'd2, 1'b1, 1'b1, 1'b0, 5'd3, 1'b0, EXP_NORMAL);

    // 2. reset asserted alone
    run_case("Reset asserted",
             1'b1, 5'd1, 5'd2, 1'b1, 1'b1, 1'b0, 5'd3, 1'b0, EXP_RESET);

    // 3. load-use hazard on rs1 only (e.g., LW x5 followed by ADDI x6, x5, 4)
    run_case("Load-use stall on rs1 only",
             1'b0, 5'd5, 5'd9, 1'b1, 1'b0, 1'b1, 5'd5, 1'b0, EXP_STALL);

    // 4. load-use hazard on rs2 only (e.g., LW x7 followed by SW x7, 0(x2))
    run_case("Load-use stall on rs2 only",
             1'b0, 5'd2, 5'd7, 1'b1, 1'b1, 1'b1, 5'd7, 1'b0, EXP_STALL);

    // 5. load-use hazard on both rs1 and rs2 (e.g., LW x4 followed by ADD x8, x4, x4)
    run_case("Load-use stall on both rs1 and rs2",
             1'b0, 5'd4, 5'd4, 1'b1, 1'b1, 1'b1, 5'd4, 1'b0, EXP_STALL);

    // 6. false-stall check: rd_EX == x0 must NOT stall
    run_case("No stall when load destination is x0",
             1'b0, 5'd0, 5'd0, 1'b1, 1'b1, 1'b1, 5'd0, 1'b0, EXP_NORMAL);

    // 7. false-stall check: ID instruction does not use rs1/rs2 (e.g., LUI/AUIPC/JAL)
    run_case("No stall when uses_rs1_ID=0 and uses_rs2_ID=0",
             1'b0, 5'd5, 5'd5, 1'b0, 1'b0, 1'b1, 5'd5, 1'b0, EXP_NORMAL);

    // 8. false-stall check: rs2 matches rd_EX, but uses_rs2_ID=0 (e.g., I-type imm bits)
    run_case("No stall when rs2 matches rd_EX but uses_rs2_ID=0",
             1'b0, 5'd1, 5'd5, 1'b1, 1'b0, 1'b1, 5'd5, 1'b0, EXP_NORMAL);

    // 9. false-stall check: non-load in EX matching rs1/rs2 (handled by forwarding)
    run_case("No stall when mem_read_EX=0 (ALU-to-ALU forwarding)",
             1'b0, 5'd5, 5'd5, 1'b1, 1'b1, 1'b0, 5'd5, 1'b0, EXP_NORMAL);

    // 10. false-stall check: load in EX, no register match
    run_case("No stall when load rd_EX does not match rs1/rs2",
             1'b0, 5'd1, 5'd2, 1'b1, 1'b1, 1'b1, 5'd3, 1'b0, EXP_NORMAL);

    // 11. taken branch/jump flush (no load-use stall)
    run_case("Taken branch/jump flush (pc_src_EX=1)",
             1'b0, 5'd1, 5'd2, 1'b1, 1'b1, 1'b0, 5'd3, 1'b1, EXP_FLUSH);

    // 12. priority check: EX flush overrides ID stall
    run_case("Priority: EX flush overrides ID load-use stall",
             1'b0, 5'd5, 5'd5, 1'b1, 1'b1, 1'b1, 5'd5, 1'b1, EXP_FLUSH);

    // 13. priority check: Reset overrides simultaneous flush + stall
    run_case("Priority: Reset overrides flush + stall",
             1'b1, 5'd5, 5'd5, 1'b1, 1'b1, 1'b1, 5'd5, 1'b1, EXP_RESET);

    // 14. priority check: Reset with stall (clr_pc & clr_if_id still asserted)
    run_case("Priority: Reset with stall asserted",
             1'b1, 5'd5, 5'd2, 1'b1, 1'b0, 1'b1, 5'd5, 1'b0, EXP_RESET_STALL);

    $display("--------------------------------------------------");
    $display("Summary: %0d passed, %0d failed", pass_count, fail_count);
    $display("--------------------------------------------------");

    if (fail_count != 0) $fatal(1, "hazard_unit testbench FAILED.");
    $finish;
  end

endmodule
