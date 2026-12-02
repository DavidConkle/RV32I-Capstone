module hazard_unit (
  input  logic       rst,
  // ID stage instruction sources
  input  logic [4:0] rs1_ID,
  input  logic [4:0] rs2_ID,
  input  logic       uses_rs1_ID,
  input  logic       uses_rs2_ID,
  // EX stage instruction info
  input  logic       mem_read_EX,
  input  logic [4:0] rd_EX,
  input  logic       pc_src_EX,

  // active high CLR; PC uses active high EN to match program_counter.sv
  // pipeline registers use active low EN_n to match top.sv
  output logic       clr_pc,
  output logic       en_pc,
  output logic       clr_if_id,
  output logic       en_n_if_id,
  output logic       clr_id_ex,
  output logic       en_n_id_ex,
  output logic       clr_ex_m,
  output logic       en_n_ex_m,
  output logic       clr_m_wb,
  output logic       en_n_m_wb
);
  logic load_use_stall;
  logic stall_effective;

  assign load_use_stall = mem_read_EX && (rd_EX != 5'd0) &&
                          ((uses_rs1_ID && (rd_EX == rs1_ID)) ||
                           (uses_rs2_ID && (rd_EX == rs2_ID)));

  // flush from EX overrides any ID stall
  assign stall_effective = load_use_stall && !pc_src_EX;

  assign clr_pc     = rst;
  assign en_pc      = !stall_effective;     // active high for program_counter

  assign clr_if_id  = rst || pc_src_EX;     // flush wrong path IF instruction
  assign en_n_if_id = stall_effective;      // hold ID instruction on load-use stall

  assign clr_id_ex  = rst || pc_src_EX || load_use_stall; // bubble (NOP) on stall or flush
  assign en_n_id_ex = 1'b0;

  assign clr_ex_m   = rst;                  // never flush older instructions/JAL link
  assign en_n_ex_m  = 1'b0;

  assign clr_m_wb   = rst;
  assign en_n_m_wb  = 1'b0;
endmodule
