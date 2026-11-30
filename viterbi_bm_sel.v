// viterbi_bm_sel.v : choosing branch metric (trellis + expected output)

module viterbi_bm_sel #(
    parameter K = 3,
    parameter G0 = 3'b111,
    parameter G1 = 3'b101,
    parameter BM_W = 6
)(
    input  wire [K-2:0]    ns,
    input  wire [BM_W-1:0] bm00,
    input  wire [BM_W-1:0] bm01,
    input  wire [BM_W-1:0] bm10,
    input  wire [BM_W-1:0] bm11,
    output wire [K-2:0]    prev_s0,
    output wire [K-2:0]    prev_s1,
    output wire [1:0]      cw0,
    output wire [1:0]      cw1,
    output wire [BM_W-1:0] bm_b0,
    output wire [BM_W-1:0] bm_b1,
    output wire            dec_bit
);
    // ns = {ns[1], ns[0]} 에 도달하기 직전의 이전 상태 2개
assign prev_s0 = {ns[0], 1'b0};
assign prev_s1 = {ns[0], 1'b1};

assign dec_bit = ns[1];

wire [K-1:0] win0 = {ns[1], prev_s0};
wire [K-1:0] win1 = {ns[1], prev_s1};

    // {G0 패리티, G1 패리티}
    assign cw0 = { ^(win0 & G0), ^(win0 & G1) };
    assign cw1 = { ^(win1 & G0), ^(win1 & G1) };

    function [BM_W-1:0] pick_bm;
        input [1:0] cw;
        input [BM_W-1:0] b00, b01, b10, b11;
        begin
            case (cw)
                2'b00:   pick_bm = b00;
                2'b01:   pick_bm = b01;
                2'b10:   pick_bm = b10;
                default: pick_bm = b11;
            endcase
        end
    endfunction

    assign bm_b0 = pick_bm(cw0, bm00, bm01, bm10, bm11);
    assign bm_b1 = pick_bm(cw1, bm00, bm01, bm10, bm11);

endmodule