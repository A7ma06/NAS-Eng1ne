`timescale 1ns/1ps
module bbo_engine #(
    parameter integer DEPTH = 16
)(
    input logic rst,clk,
    input logic [DEPTH-1:0] all_valid,
    input logic [DEPTH-1:0] all_side,
    input logic [DEPTH-1:0][31:0] all_price,

    output logic [31:0] best_bid,
    output logic [31:0] best_ask,
    output logic best_bid_valid,
    output logic best_ask_valid
);

logic [DEPTH-1:0][32:0] bid_slot, ask_slot;
logic [DEPTH-1:1][32:0] bid_win, ask_win;
logic [2*DEPTH-1:0][32:0] bid, ask;

assign bid = {bid_slot, bid_win, 33'd0};
assign ask = {ask_slot, ask_win, 33'd0};

genvar s, n;

generate

    for (s = 0; s < DEPTH; s++) begin : g_slot

        assign bid_slot[s] =
            (all_valid[s] && all_side[s])
            ? {1'b1, all_price[s]} : 33'd0;

        assign ask_slot[s] =
            (all_valid[s] && !all_side[s])
            ? {1'b1, ~all_price[s]} : 33'd0;

    end
    for (n = 1; n < DEPTH; n++) begin : g_node
            logic bid_pick, ask_pick;   // 1 = left one wins

        if (n >= DEPTH/2) begin : g_slots       // round 1
            assign bid_pick = bid[2*n][32] && (!bid[2*n+1][32] ||
                              all_price[2*n-DEPTH] > all_price[2*n+1-DEPTH]);
            assign ask_pick = ask[2*n][32] && (!ask[2*n+1][32] ||
                              all_price[2*n-DEPTH] < all_price[2*n+1-DEPTH]);
        end
        else begin : g_winners                  // rounds 2 to 4, same as before
            assign bid_pick = bid[2*n] > bid[2*n+1];
            assign ask_pick = ask[2*n] > ask[2*n+1];
        end

        always_ff @(posedge clk) begin

            if (rst) begin
                bid_win[n] <= '0;
                ask_win[n] <= '0;
            end

            else begin

                bid_win[n] <=
                    bid_pick ? bid[2*n] : bid[2*n+1];

                ask_win[n] <=
                    ask_pick ? ask[2*n] : ask[2*n+1];

            end
        end

    end
endgenerate

assign best_bid_valid = bid_win[1][32];
assign best_bid = bid_win[1][31:0];

assign best_ask_valid = ask_win[1][32];
assign best_ask = ~ask_win[1][31:0];

endmodule
