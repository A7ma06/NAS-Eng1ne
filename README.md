# NAS-Eng1ne V3

**A new order every 3 clocks. The best bid and ask 7 clocks later, every single time. Running at 200 MHz on a real FPGA.**

A 16-slot order book in SystemVerilog. You send it orders to add, cancel or trade, and it gives you back the best bid and ask.

| | V2 | V3 | |
|---|---:|---:|---:|
| Typical answer | 193 ns | **35 ns** | **5.5× faster** |
| Worst answer | 233 ns | **35 ns** | **6.7× faster** |
| Orders per second | 4.9 million | **66.7 million** | **13.6× more** |
| Clock | 150 MHz | **200 MHz** | 1.33× |
| Size in the board test | 212 LUTs, 103 FFs | 1,144 LUTs, 1,135 FFs | the price I paid |

The whole engine on its own is 2,152 LUTs, which is 1.6% of the chip. V2 is still here under the [`v2` tag](https://github.com/A7ma06/NAS-Eng1ne/tree/v2).

## Why I rebuilt it

I was reading *SystemVerilog for Design* and realised there could be a better way to do this. V2 checked one slot at a time, and it did that twice for every order: once to find the order, then again to find the best price. I got so excited to fix it that I didn't sleep.

## What changed

![V2 searches one slot at a time and takes 20 to 35 clocks. V3 checks all 16 slots at once and always takes 7.](docs/assets/v2-vs-v3.svg)

| | V2 | V3 | Why |
|---|---|---|---|
| [Order store](hw/rtl/order_store.sv) | Shows one slot per clock | Shows all 16 slots, all the time | Nothing has to queue for it |
| [Finding the order](hw/rtl/order_manager.sv) | Counts through the slots | 16 comparators at once | 16 clocks become 1 |
| [Best price](hw/rtl/bbo_engine.sv) | Scans all 16 slots again | Knockout: 16, 8, 4, 2, 1 | 16 clocks become 4 |
| [Control](hw/rtl/market_top.sv) | A state machine makes the parts take turns | No turns, they overlap | A new order every 3 clocks |

![Orders A, B and C overlap, starting three clocks apart.](docs/assets/pipeline.svg)

## Getting to 200 MHz

My first try only reached 183 MHz. I could've settled for 190 and gone to bed, but I wanted 200.

What clicked was going through the Vivado timing report and the path diagram. It made me understand my own design a lot more closely and gave me ideas for what to fix.

![The clock limit goes from 183 to 193 to 197 to 213 MHz.](docs/assets/timing.svg)

| What was slow | What I did |
|---|---|
| **Trade check.** One 32-bit compare, then a decision, then 65 registers, all in one clock | Every slot compares its own quantity two clocks earlier |
| **Price knockout.** It checked if a slot was valid, then compared prices | Do both at the same time, then pick the winner |
| **Zero check.** Looked at 32 bits right before writing | Check it one clock earlier and save the answer in 1 bit |

It's the same idea each time: **don't make the last step wait for something you could've worked out earlier.** The worst path went from 7 levels of logic to 3, and it still takes 7 clocks.

The zero check was one extra flip-flop, and it took me from just missing to 0.317 ns to spare. [Timing](docs/reports/timing.rpt) · [Size](docs/reports/utilisation.rpt) · [Routing](docs/reports/route.rpt)

## On the board

![V2 takes 11.1 microseconds for 48 orders. V3 takes 2.6.](docs/assets/board.svg)

I ran it on a Nexys Video at 200 MHz with the same 48 orders I used for V2. All 48 answers were right, including the 9 orders it's meant to reject, and all 2,048 samples I captured matched the simulation. [Capture](docs/board/capture.csv) · [Timing](docs/board/timing.rpt) · [Size](docs/board/utilisation.rpt)

This test sends one order at a time, so it proves the answers and the 7 clocks. The new order every 3 clocks is checked in simulation for now.

## Run it yourself

You need Python 3.12 or newer and Icarus Verilog 12.

```sh
git clone https://github.com/A7ma06/NAS-Eng1ne
cd NAS-Eng1ne
python3 -m pip install -r verification/requirements.txt
python3 verification/run.py
```

You should get exactly this:

```
15 directed tests passed
30,000 random orders matched the Python book, 6,244 of them correctly rejected
Answer after 7 clocks every time, 35 ns at 200 MHz
New order every 3 clocks, 66.7 million orders/s at 200 MHz
```

It checks every answer, and the whole book after every order, against a [separate Python version](verification/order_book.py).

To check my board capture yourself:

```sh
python3 verification/check_board.py
```

With Vivado 2026.1:

```sh
vivado -mode batch -source hw/vivado/timing.tcl   # timing of the engine
vivado -mode batch -source hw/board/build.tcl     # bitstream for a Nexys Video
```

On the board, LED1 means it passed and LED2 means it failed. [capture.tcl](hw/board/capture.tcl) records the run.

## Use it

Top module: [`market_top`](hw/rtl/market_top.sv). Send one 128-bit word when `in_valid` and `in_ready` are both high. When `done` goes high, read the prices and `error`.

| Bits | Field |
|---|---|
| 127:126 | 0 add, 1 cancel, 2 trade |
| 125:118 | Symbol. Stored but not used yet, so keep to one symbol |
| 117:86 | Order ID |
| 85:54 | Price |
| 53:22 | Quantity |
| 21:1 | Spare |
| 0 | 1 buy, 0 sell |

`error` means the order was rejected: an ID that's already in the book, an ID that isn't there, zero quantity, a trade bigger than the order, or a full book.

## Next: V4

Every order in V3 lives in flip-flops. That's why it's so fast, but it's also why it can't get big. V4 moves the book into block RAM and grows it to 1,000 to 4,000 orders, maybe with AXI too. And a lot more timing work, because that was the best part.

---

V2 times are from its own 10,000-order benchmark at 150 MHz.
