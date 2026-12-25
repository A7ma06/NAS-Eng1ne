`timescale 1ns/1ps
module board_top #(parameter integer RELEASE_BITS=21) (
    input wire clk, cpu_resetn,
    input wire [1:0] sw,
    output reg [7:0] led
);
    // 100 MHz x 10 / 5. Keep the analyser clock running during CPU RESET.
    wire feedback, fb_buf, clk_out, engine_clk, locked;
    MMCME2_BASE #(
        .CLKIN1_PERIOD(10.0), .DIVCLK_DIVIDE(1),
        .CLKFBOUT_MULT_F(10.0), .CLKOUT0_DIVIDE_F(5.0)
    ) mmcm (
        .CLKIN1(clk), .RST(1'b0), .PWRDWN(1'b0),
        .CLKFBOUT(feedback), .CLKFBIN(fb_buf), .CLKOUT0(clk_out), .LOCKED(locked)
    );
    BUFG fb (.I(feedback), .O(fb_buf));
    BUFG engine_clock (.I(clk_out), .O(engine_clk));

    // Track the 100 MHz clock. Bit 4 toggles every 16 reference cycles.
    reg [4:0] divider = 0;
    always @(posedge clk) divider <= divider + 1'b1;
    (* ASYNC_REG="TRUE" *) reg [1:0] ref_sync = 0;
    (* ASYNC_REG="TRUE" *) reg [1:0] reset_sync = 0;
    (* ASYNC_REG="TRUE" *) reg [1:0] switches_meta = 0, switches = 0;
    (* ASYNC_REG="TRUE" *) reg [1:0] lock_sync = 0;
    reg [RELEASE_BITS-1:0] stable = 0;
    reg rst = 1;
    reg [26:0] heartbeat = 0;

    always @(posedge engine_clk) begin
        ref_sync <= {ref_sync[0], divider[4]};
        reset_sync <= {reset_sync[0], cpu_resetn};
        lock_sync <= {lock_sync[0], locked};
        switches_meta <= sw;
        switches <= switches_meta;
        heartbeat <= heartbeat + 1'b1;
        if (!lock_sync[1] || !reset_sync[1]) begin
            stable <= 0;
            rst <= 1;
        end else if (!(&stable)) stable <= stable + 1'b1;
        else rst <= 0;
    end

    wire [127:0] data;
    wire valid, ready, done, error, bid_valid, ask_valid, passed, failed;
    wire [31:0] best_bid, best_ask;
    wire [5:0] idx, completed, rejected;
    wire accept_event = valid && ready;

    replay48 demo (
        .clk(engine_clk), .rst(rst), .ready(ready), .done(done), .error(error),
        .bid(best_bid), .ask(best_ask), .bid_valid(bid_valid), .ask_valid(ask_valid),
        .valid(valid), .data(data), .passed(passed), .failed(failed),
        .idx(idx), .completed(completed), .rejected(rejected)
    );

    market_top #(.DEPTH(16)) engine (
        .clk(engine_clk), .rst(rst), .in_data(data), .in_valid(valid), .in_ready(ready),
        .busy(), .done(done), .error(error), .best_bid(best_bid), .best_ask(best_ask),
        .best_bid_valid(bid_valid), .best_ask_valid(ask_valid)
    );

    always @* begin
        case (switches)
            2'b01: led = {2'b00, completed};
            2'b10: led = {2'b00, rejected};
            2'b11: led = {2'b00, idx};
            default: led = {4'b0, !rst && !passed && !failed, failed, passed, heartbeat[26]};
        endcase
    end

    wire [139:0] event_detail = {data, idx, ref_sync[1], failed, passed, ask_valid, bid_valid, error};
    market_ila trace (
        .clk(engine_clk), .probe0(accept_event), .probe1(done),
        .probe2(best_bid), .probe3(best_ask), .probe4(event_detail)
    );
endmodule
