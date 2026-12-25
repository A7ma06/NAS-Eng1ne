`timescale 1ns/1ps

module market_top #(
    parameter integer DEPTH = 16
    )(
    input  logic         clk,
    input  logic         rst,

    input  logic [127:0] in_data,
    input  logic         in_valid,
    output logic         in_ready,

    output logic         busy,
    output logic         done,
    output logic         error,

    output logic [31:0]  best_bid,
    output logic [31:0]  best_ask,
    output logic         best_bid_valid,
    output logic         best_ask_valid
);

logic [1:0] msg_type;
logic [7:0] symbol_id;
logic [31:0] order_id, price, quantity;
logic side;

logic parsed_valid, parser_ready;
logic cmd_ready;
logic manager_done, manager_error,manager_busy;
localparam integer ROUNDS = $clog2(DEPTH);

logic [ROUNDS:0] valid_pipe;
logic [ROUNDS:0] error_pipe;

logic [DEPTH-1:0] all_valid;
logic [DEPTH-1:0] all_side;
logic [DEPTH-1:0][31:0] all_price;

message_parser parser (
    .clk(clk),
    .rst(rst),

    .in_data(in_data),
    .in_valid(in_valid && in_ready),
    .in_ready(parser_ready),

    .msg_type(msg_type),
    .side(side),
    .symbol_id(symbol_id),
    .order_id(order_id),
    .price(price),
    .quantity(quantity),
    .out_valid(parsed_valid)
);
order_manager #(
    .DEPTH(DEPTH)
 ) manager (
    .clk(clk),
    .rst(rst),

    .cmd_valid(parsed_valid),
    .cmd_ready(cmd_ready),
    .cmd_type(msg_type),

    .order_id(order_id),
    .symbol_id(symbol_id),
    .side(side),
    .price(price),
    .quantity(quantity),

    .busy(manager_busy),
    .done(manager_done),
    .error(manager_error),

    .all_valid(all_valid),
    .all_side(all_side),
    .all_price(all_price)
);
bbo_engine #(
    .DEPTH(DEPTH)
 ) bbo (
    .clk(clk),
    .rst(rst),
    .all_valid(all_valid),
    .all_side(all_side),
    .all_price(all_price),

    .best_bid(best_bid),
    .best_ask(best_ask),
    .best_bid_valid(best_bid_valid),
    .best_ask_valid(best_ask_valid)
);

assign in_ready = cmd_ready;

assign busy = !rst &&
              (manager_busy || (|valid_pipe));

assign done = !rst && valid_pipe[ROUNDS];

assign error = done && error_pipe[ROUNDS];


always_ff @(posedge clk) begin

    if (rst) begin
        valid_pipe <= '0;
        error_pipe <= '0;
    end else begin

        valid_pipe <= {
            valid_pipe[ROUNDS-1:0], manager_done};

        error_pipe <= {error_pipe[ROUNDS-1:0],manager_error};
    end
    end

    endmodule