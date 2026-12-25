`timescale 1ns/1ps
module order_store#(
    parameter integer DEPTH = 16
    )(
    input logic clk,
    input logic rst,
    input logic write_enable,
    input logic write_fields,
    input logic valid,
    input logic side,
    input logic [7:0] symbol_id,
    input logic [31:0] order_id,
    input logic [31:0] price,
    input logic [31:0] quantity,
    input logic [$clog2(DEPTH)-1:0] write_address,


    output logic [DEPTH-1:0]       all_valid,
    output logic [DEPTH-1:0]       all_side,
    output logic [DEPTH-1:0][31:0] all_order_id,
    output logic [DEPTH-1:0][31:0] all_price,
    output logic [DEPTH-1:0][31:0] all_quantity

);

    logic        valid_mem     [0:DEPTH-1];
    logic [31:0] order_id_mem  [0:DEPTH-1];
    logic [7:0]  symbol_id_mem [0:DEPTH-1];
    logic        side_mem      [0:DEPTH-1];
    logic [31:0] price_mem     [0:DEPTH-1];
    logic [31:0] quantity_mem  [0:DEPTH-1];
    integer i;

always_ff @ (posedge clk) begin
    if (rst) begin 
    for(i=0; i<DEPTH; i++) begin 
    valid_mem[i] <= 1'b0;
    end
    end

else if (write_enable) begin

    valid_mem[write_address] <= valid;
    quantity_mem[write_address] <= quantity;

    if (write_fields) begin
        order_id_mem[write_address] <= order_id;
        symbol_id_mem[write_address] <= symbol_id;
        side_mem[write_address] <= side;
        price_mem[write_address] <= price;
    end

end
end

genvar g;

generate
    for (g = 0; g < DEPTH; g++) begin : g_read

        assign all_valid[g]    = valid_mem[g];
        assign all_side[g]     = side_mem[g];
        assign all_order_id[g] = order_id_mem[g];
        assign all_price[g]    = price_mem[g];
        assign all_quantity[g] = quantity_mem[g];

    end
endgenerate



endmodule 