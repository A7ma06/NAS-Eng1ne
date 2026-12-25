`timescale 1ns/1ps
module replay48 (
    input  wire clk, rst, ready, done, error,
    input  wire [31:0] bid, ask,
    input  wire bid_valid, ask_valid,
    output wire valid, passed, failed,
    output reg [127:0] data,
    output reg [5:0] idx, completed, rejected
);
    localparam [1:0] ADD=0, CANCEL=1, TRADE=2, INVALID=3;
    typedef enum logic [2:0] {LOAD, SEND, WAIT_RESULT, CHECK, PASS, FAIL} state_t;
    state_t state;

    // In this test table all real prices are positive. Zero means an empty side.
    function automatic [194:0] row(
        input [1:0] op, input [31:0] id, price, qty, input buy,
        input reject, input [31:0] exp_bid, exp_ask
    );
        row = {op, 8'd1, id, price, qty, 21'd0, buy,
               reject, |exp_bid, |exp_ask, exp_bid, (exp_ask == 0 ? 32'hffffffff : exp_ask)};
    endfunction

    reg [194:0] vector;
    reg [66:0] expected, actual;
    reg [7:0] timeout_count;
    assign valid = (state == SEND) && !rst;
    assign passed = (state == PASS);
    assign failed = (state == FAIL);

    always @* begin
        case (idx)
            //              op       ID   px  qty B  err bid  ask

            // Original hardware replay and return to empty
             0: vector = row(ADD    ,  1, 100, 50, 1, 0, 100,   0);
             1: vector = row(ADD    ,  2, 105, 20, 1, 0, 105,   0);
             2: vector = row(ADD    ,  3, 110, 30, 0, 0, 105, 110);
             3: vector = row(CANCEL ,  2,   0,  0, 0, 0, 100, 110);
             4: vector = row(TRADE  ,  3,   0, 10, 0, 0, 100, 110);
             5: vector = row(TRADE  ,  3,   0, 20, 0, 0, 100,   0);
             6: vector = row(CANCEL ,  1,   0,  0, 0, 0,   0,   0);

            // Missing IDs, zero quantity and invalid opcode
             7: vector = row(CANCEL , 99,   0,  0, 0, 1,   0,   0);
             8: vector = row(TRADE  , 99,   0,  5, 0, 1,   0,   0);
             9: vector = row(ADD    ,  4,  90,  0, 1, 1,   0,   0);
            10: vector = row(INVALID,  5,   0,  0, 0, 1,   0,   0);

            // Duplicate ID, tied bids and fills at the best ask
            11: vector = row(ADD    ,  4, 100, 25, 1, 0, 100,   0);
            12: vector = row(ADD    ,  4, 109, 20, 1, 1, 100,   0);
            13: vector = row(ADD    ,  5, 100, 40, 1, 0, 100,   0);
            14: vector = row(ADD    ,  6, 115, 40, 0, 0, 100, 115);
            15: vector = row(ADD    ,  7, 110, 12, 0, 0, 100, 110);
            16: vector = row(TRADE  ,  7,   0, 13, 0, 1, 100, 110);
            17: vector = row(TRADE  ,  7,   0,  0, 0, 1, 100, 110);
            18: vector = row(TRADE  ,  7,   0, 11, 0, 0, 100, 110);
            19: vector = row(TRADE  ,  7,   0,  1, 0, 0, 100, 115);
            20: vector = row(CANCEL ,  4,   0,  0, 0, 0, 100, 115);
            21: vector = row(TRADE  ,  5,   0, 40, 0, 0,   0, 115);
            22: vector = row(CANCEL ,  6,   0,  0, 0, 0,   0,   0);

            // Fill all 16 slots with alternating sides
            23: vector = row(ADD    ,  8, 102,  3, 1, 0, 102,   0);
            24: vector = row(ADD    ,  9, 120, 10, 0, 0, 102, 120);
            25: vector = row(ADD    , 10, 103, 11, 1, 0, 103, 120);
            26: vector = row(ADD    , 11, 119, 12, 0, 0, 103, 119);
            27: vector = row(ADD    , 12, 104, 13, 1, 0, 104, 119);
            28: vector = row(ADD    , 13, 118, 14, 0, 0, 104, 118);
            29: vector = row(ADD    , 14, 105, 15, 1, 0, 105, 118);
            30: vector = row(ADD    , 15, 117, 16, 0, 0, 105, 117);
            31: vector = row(ADD    , 16, 106, 17, 1, 0, 106, 117);
            32: vector = row(ADD    , 17, 116, 18, 0, 0, 106, 116);
            33: vector = row(ADD    , 18, 107, 19, 1, 0, 107, 116);
            34: vector = row(ADD    , 19, 115, 20, 0, 0, 107, 115);
            35: vector = row(ADD    , 20, 108, 21, 1, 0, 108, 115);
            36: vector = row(ADD    , 21, 114, 22, 0, 0, 108, 114);
            37: vector = row(ADD    , 22, 109, 23, 1, 0, 109, 114);
            38: vector = row(ADD    , 23, 113, 24, 0, 0, 109, 113);

            // Overflow, last-slot reuse and quote recovery
            39: vector = row(ADD    , 24, 111,  4, 1, 1, 109, 113);
            40: vector = row(CANCEL , 23,   0,  0, 0, 0, 109, 114);
            41: vector = row(ADD    , 24, 111,  4, 1, 0, 111, 114);
            42: vector = row(TRADE  , 24,   0,  2, 0, 0, 111, 114);
            43: vector = row(TRADE  , 24,   0,  3, 0, 1, 111, 114);
            44: vector = row(TRADE  , 24,   0,  2, 0, 0, 109, 114);
            45: vector = row(ADD    , 25, 112,  7, 0, 0, 109, 112);
            46: vector = row(CANCEL , 22,   0,  0, 0, 0, 108, 112);
            47: vector = row(CANCEL , 25,   0,  0, 0, 0, 108, 114);
            default: vector = 0;
        endcase
    end

    always @(posedge clk) begin
        if (rst) begin
            state <= LOAD;
            idx <= 0;
            data <= 0;
            timeout_count <= 0;
            completed <= 0;
            rejected <= 0;
        end else begin
            timeout_count <= timeout_count + 1'b1;
            case (state)
                LOAD: begin
                    {data, expected} <= vector;
                    timeout_count <= 0;
                    state <= SEND;
                end
                SEND: begin
                    if (ready) state <= WAIT_RESULT;
                    else if (&timeout_count) state <= FAIL;
                end
                WAIT_RESULT: begin
                    if (done) begin
                        actual <= {error, bid_valid, ask_valid, bid, ask};
                        completed <= completed + 1'b1;
                        if (error) rejected <= rejected + 1'b1;
                        state <= CHECK;
                    end else if (&timeout_count) state <= FAIL;
                end
                CHECK: begin
                    if (actual != expected) state <= FAIL;
                    else if (idx == 47) state <= PASS;
                    else begin
                        idx <= idx + 1'b1;
                        state <= LOAD;
                    end
                end
                PASS: state <= PASS;
                default: state <= FAIL;
            endcase
        end
    end
endmodule
