import rv32i_pkg::*;

module branch_unit (
  input  logic [31:0] d1,
  input  logic [31:0] d2,
  input  logic [2:0]  compare_type,
  input  logic        branch,
  input  logic        jump,
  output logic        pc_src
);
  logic cond_met;

  always_comb begin
    case (compare_type)
      BEQ:     cond_met = (d1 == d2);
      BNE:     cond_met = (d1 != d2);
      BLT:     cond_met = ($signed(d1) <  $signed(d2));
      BGE:     cond_met = ($signed(d1) >= $signed(d2));
      BLTU:    cond_met = (d1 <  d2);
      BGEU:    cond_met = (d1 >= d2);
      default: cond_met = 1'b0;
    endcase
  end

  assign pc_src = jump || (branch && cond_met);
endmodule
