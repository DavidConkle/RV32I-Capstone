import rv32i_pkg ::*;

module cmp_unit (
    input [31:0] rs1,
    input [31:0] rs2,
    input [2:0] comparison,
    output logic cmp_true
);

    always_comb begin
        case(comparison)
            BEQ: cmp_true = (rs1 == rs2);
            BNE: cmp_true = (rs1 != rs2);
            BLT: cmp_true = ($signed(rs1) < $signed(rs2));
            BGE: cmp_true = ($signed(rs1) >= $signed(rs2));
            BLTU: cmp_true = (rs1 < rs2);
            BGEU: cmp_true = (rs1 >= rs2);
            default: cmp_true = 1'b0;
        endcase
    end
endmodule
