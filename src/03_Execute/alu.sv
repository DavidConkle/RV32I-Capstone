import rv32i_pkg::*; // pulls in the package so we can use the enum codes in this module

module alu (
    // given two 32-bit inputs a and b, perform the operation specified by op and return the result
    input  logic [31:0] a,
    input  logic [31:0] b,
    input  logic [3:0]  op,
    output logic [31:0] result
);

    always_comb begin
        case (op)
            ADD:  result = a + b;
            SUB:  result = a - b;
            AND:  result = a & b;
            OR:   result = a | b;
            XOR:  result = a ^ b;
            SLL:  result = a << b[4:0];             // logical left shift by the lower 5 bits of b (shifts 0-31 bits)
            SRL:  result = a >> b[4:0];             // logical right shift by the lower 5 bits of b
            SRA:  result = $signed(a) >>> b[4:0];   // arithmetic right shift by the lower 5 bits of b
            SLT:  result = ($signed(a) < $signed(b)) ? 32'b1 : 32'b0; // set less than
            SLTU: result = (a < b) ? 32'b1 : 32'b0; // set less than unsigned
            PASSB: result = b;
            default: result = 32'b0;
        endcase
    end
endmodule
