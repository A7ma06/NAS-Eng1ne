`timescale 1ns/1ps
module order_manager #(
    parameter integer DEPTH = 16
)(
    input logic clk,
    input logic rst,

    input logic cmd_valid,
    input logic [1:0] cmd_type,
    input logic [31:0] order_id,
    input logic [7:0] symbol_id,
    input logic side,
    input logic [31:0] price,
    input logic [31:0] quantity,

    output logic cmd_ready,busy,error,done,
    output logic [DEPTH-1:0] all_valid,
    output logic [DEPTH-1:0] all_side,
    output logic [DEPTH-1:0][31:0] all_price
);
// declarations
    localparam logic [1:0] ADD    = 2'b00;
    localparam logic [1:0] CANCEL = 2'b01;
    localparam logic [1:0] TRADE  = 2'b10;
    localparam integer AW = $clog2(DEPTH);

    logic write_enable;
    logic [AW-1:0] write_address;
    logic write_valid;

    logic [1:0]  cmd_type_q;
    logic [31:0] order_id_q;
    logic [7:0]  symbol_id_q;
    logic        side_q;
    logic [31:0] price_q;
    logic [31:0] quantity_q;

    logic [31:0] store_quantity;


    logic [DEPTH-1:0][31:0] all_order_id;
    logic [DEPTH-1:0][31:0] all_quantity;

    logic [DEPTH-1:0] hit_q;
    logic [DEPTH-1:0] free_q;
    logic [DEPTH-1:0] enough_q;
    logic trade_ok_q;
    logic qty_zero_q;

    logic [AW-1:0] hit_addr, free_addr;
    logic [AW-1:0] hit_addr_q, free_addr_q;

    logic [31:0] hit_quantity;
    logic [31:0] hit_quantity_q;

    logic hit_any_q, free_any_q;

order_store #(
    .DEPTH(DEPTH)
 ) store (
    .clk(clk),
    .rst(rst),

    .write_enable(write_enable),
    .write_fields(cmd_type_q == ADD),
    .write_address(write_address),

    .valid(write_valid),
    .order_id(order_id_q),
    .symbol_id(symbol_id_q),
    .side(side_q),
    .price(price_q),
    .quantity(store_quantity),

    .all_valid(all_valid),
    .all_side(all_side),
    .all_order_id(all_order_id),
    .all_price(all_price),
    .all_quantity(all_quantity)
);

typedef enum logic [1:0] {
    IDLE,
    MATCH,
    LOOKUP,
    WRITE
} state_t;

state_t state;

assign cmd_ready =
    ((state == IDLE) || (state == WRITE)) && !rst;

always_ff @(posedge clk) begin
    if (rst)
        state <= IDLE;
    else begin
        case (state)
        IDLE, WRITE:
                state <= cmd_valid ? MATCH : IDLE;

            MATCH:
                state <= LOOKUP;

            LOOKUP:
                state <= WRITE;

            default:
                state <= IDLE;

        endcase
    end
end

assign busy = !rst && (state != IDLE);

always_ff @(posedge clk) begin

    if (cmd_valid && cmd_ready) begin

        cmd_type_q  <= cmd_type;
        order_id_q  <= order_id;
        symbol_id_q <= symbol_id;
        side_q      <= side;
        price_q     <= price;
        quantity_q  <= quantity;

    end

end


integer i;

always_ff @(posedge clk) begin

    for (i = 0; i < DEPTH; i++) begin

        hit_q[i] <= all_valid[i] &&
                    (all_order_id[i] == order_id_q);
        enough_q[i] <= (all_quantity[i] >= quantity_q); 

    end

    free_q <= ~all_valid;

end
integer j;

always_comb begin

    hit_addr = '0;
    free_addr = '0;
    hit_quantity = '0;

    for (j = DEPTH-1; j >= 0; j--) begin

        if (hit_q[j])
            hit_addr = hit_addr | j[AW-1:0];

        if (free_q[j])
            free_addr = j[AW-1:0];

        hit_quantity = hit_quantity |
            (all_quantity[j] & {32{hit_q[j]}});

    end
end

always_ff @(posedge clk) begin

    hit_any_q <= |hit_q;
    trade_ok_q <= |(hit_q & enough_q);
    qty_zero_q <= (quantity_q == 0);
    free_any_q <= |free_q;

    hit_addr_q <= hit_addr;
    free_addr_q <= free_addr;

    hit_quantity_q <= hit_quantity;

end

logic bad;

always_comb begin

    case (cmd_type_q)

        ADD:
            bad = hit_any_q ||
                  !free_any_q ||
                  qty_zero_q;

        CANCEL:
            bad = !hit_any_q;

        TRADE:
            bad = !trade_ok_q ||
                  qty_zero_q;

        default:
            bad = 1'b1;

    endcase

end
assign done = (state == WRITE);
assign error = done && bad;

assign write_enable = done && !bad;

assign write_address =
    (cmd_type_q == ADD) ? free_addr_q : hit_addr_q;


always_comb begin

    write_valid = 1'b1;
    store_quantity = quantity_q;

    if (cmd_type_q == CANCEL) begin
        write_valid = 1'b0;
        store_quantity = '0;
    end

    else if (cmd_type_q == TRADE) begin
        store_quantity =
            hit_quantity_q - quantity_q;

        write_valid =
            (hit_quantity_q != quantity_q);
    end

end

endmodule