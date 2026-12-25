// Simulate the whole board design. The clock chip and the ILA are simple models.
`timescale 1ns/1ps
module BUFG(input wire I, output wire O);
    assign O = I;
endmodule
module MMCME2_BASE #(
    parameter real CLKIN1_PERIOD=0,
    parameter integer DIVCLK_DIVIDE=1,
    parameter real CLKFBOUT_MULT_F=0,
    parameter real CLKOUT0_DIVIDE_F=0
)(input wire CLKIN1,RST,PWRDWN,CLKFBIN, output wire CLKFBOUT, output reg CLKOUT0=0, LOCKED=0);
    localparam real VCO = (1000.0/CLKIN1_PERIOD)*CLKFBOUT_MULT_F/DIVCLK_DIVIDE;
    initial if (VCO<600 || VCO>1200) $fatal(1,"VCO out of bounds");
    assign CLKFBOUT=CLKIN1;
    always #(500.0*CLKOUT0_DIVIDE_F/VCO) CLKOUT0 = ~CLKOUT0;
    integer count=0;
    always @(posedge CLKIN1) begin
        if (RST || PWRDWN) begin count<=0; LOCKED<=0; end
        else if (count<8) count<=count+1;
        else LOCKED<=1;
    end
endmodule

// Simulation-only replacement for the ILA. Sample the same five inputs.
module market_ila(input wire clk, probe0, probe1, input wire [31:0] probe2, probe3,
                  input wire [139:0] probe4);
    integer f, n = -1;
    reg [205:0] samples [0:2047];
    integer i;
    initial f = $fopen("board_sim.csv","w");
    always @(posedge clk) begin
        if (n < 0 && probe0) n = 32;
        if (n < 0) begin
            for (i=0; i<31; i=i+1) samples[i] = samples[i+1];
            samples[31] = {probe0,probe1,probe2,probe3,probe4};
        end
        if (n >= 0 && n < 2048) begin
            samples[n] = {probe0,probe1,probe2,probe3,probe4};
            if (n == 2047) begin
                $fdisplay(f, "Sample in Buffer,Sample in Window,TRIGGER,accept_event,done,best_bid[31:0],best_ask[31:0],event_detail[139:0]");
                $fdisplay(f, "Radix - UNSIGNED,UNSIGNED,UNSIGNED,HEX,HEX,HEX,HEX,HEX");
                for (i=0; i<2048; i=i+1)
                    $fdisplay(f,"%0d,%0d,%0d,%h,%h,%h,%h,%h",i,i,i==32,samples[i][205],samples[i][204],samples[i][203:172],samples[i][171:140],samples[i][139:0]);
                $fclose(f);
            end
            n=n+1;
        end
    end
endmodule

module tb_board;
    reg clk=0, cpu_resetn=0;
    reg [1:0] sw=0;
    wire [7:0] led;
    always #5 clk=~clk;
    board_top #(.RELEASE_BITS(7)) dut(.*);

    initial begin
        repeat (40) @(negedge clk);
        cpu_resetn = 1;
        repeat (2300) @(negedge dut.engine_clk);
        if (led[3:1] !== 3'b001) $fatal(1,"Failed at order %0d",dut.idx);
        sw=1; repeat (4) @(negedge dut.engine_clk);
        if (led !== 48) $fatal(1,"Wrong number of answers");
        sw=2; repeat (4) @(negedge dut.engine_clk);
        if (led !== 9) $fatal(1,"Wrong number of rejections");
        $display("BOARD TEST PASSED");
        $finish;
    end
    initial #50000 $fatal(1,"Timeout");
endmodule
