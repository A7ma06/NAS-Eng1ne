`timescale 1ns/1ps
module message_parser (

input logic             clk,rst,in_valid,
input logic [127:0]     in_data,

output logic [1:0]      msg_type,
output logic            side,out_valid,in_ready,
output logic [7:0]      symbol_id,
output logic [31:0]     order_id,
output logic [31:0]     price,
output logic [31:0]     quantity
);

assign in_ready  = 1'b1;

assign msg_type  = in_data[127:126];
assign symbol_id = in_data[125:118];
assign order_id  = in_data[117:86];
assign price     = in_data[85:54];
assign quantity  = in_data[53:22];
assign side      = in_data[0];

assign out_valid = in_valid && !rst;


endmodule 