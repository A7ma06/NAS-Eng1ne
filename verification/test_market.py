import csv
import random
from collections import deque

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import FallingEdge, ReadOnly

from order_book import ADD, CANCEL, TRADE, BUY, DEPTH, MAX_PRICE, update, best_prices

SEED = 42
N = 10_000
LATENCY = 3 + (DEPTH - 1).bit_length()  # 3 clocks to update, then one per tree round
INTERVAL = 3
PERIOD_NS = 5  # 200 MHz
SYMBOL = 1
NAMES = ["ADD", "CANCEL", "TRADE", "RESERVED"]


def random_price(rng):
    side = rng.randrange(2)
    price = rng.randint(90, 100) if side == BUY else rng.randint(101, 110)
    return side, price


def mixed_message(rng, orders, new_id):
    # Mix fresh IDs with live ones so we get partial trades and duplicate adds.
    roll = rng.randrange(100)
    if roll < 43:
        side, price = random_price(rng)
        if rng.randrange(50) == 0:
            price = 0 if side == BUY else MAX_PRICE
        if orders and rng.randrange(12) == 0:
            new_id = rng.choice(list(orders))
        return ADD, new_id, price, rng.randint(0, 50), side

    if roll >= 98:
        return 3, new_id, 0, 0, 0

    order_id = new_id
    if orders and rng.randrange(10) != 0:
        order_id = rng.choice(list(orders))

    if roll < 63:
        return CANCEL, order_id, 0, 0, 0

    qty = 1
    if order_id in orders:
        remaining = orders[order_id][2]
        qty = rng.choice([0, remaining + 1, remaining, remaining, rng.randint(1, remaining)])
    return TRADE, order_id, 0, qty, 0


def valid_message(rng, orders, new_id):
    roll = rng.randrange(100)
    # Replay the same workload at every depth, with at most 16 live orders.
    if not orders or (roll < 40 and len(orders) < min(16, DEPTH)):
        side, price = random_price(rng)
        return ADD, new_id, price, rng.randint(1, 100), side

    order_id = rng.choice(list(orders))
    if 40 <= roll < 60:
        return CANCEL, order_id, 0, 0, 0

    remaining = orders[order_id][2]
    qty = rng.choice([remaining, rng.randint(1, remaining)])
    return TRADE, order_id, 0, qty, 0


def pack(kind, order_id, price, quantity, side):
    return ((kind << 126) | (SYMBOL << 118) | (order_id << 86) |
            (price << 54) | (quantity << 22) | side)


def read_orders(store):
    # Compare by ID. The model doesn't need to know which slot the RTL picked.
    orders = {}
    for i in range(DEPTH):
        if int(store.valid_mem[i].value):
            order_id = int(store.order_id_mem[i].value)
            assert order_id not in orders, f"Duplicate ID {order_id}"
            orders[order_id] = (int(store.side_mem[i].value),
                                int(store.price_mem[i].value),
                                int(store.quantity_mem[i].value))
    return orders


async def run_stream(dut, message, filename, gaps=False):
    rng = random.Random(SEED)
    gap_rng = random.Random(SEED + 1)  # Same orders with or without gaps
    orders = {}
    waiting = deque()   # Accepted, no answer yet
    books = deque()     # Expected book after each order that is still being written
    results = []
    sent = 0
    check_book = False

    dut.rst.value = 1
    dut.in_valid.value = 0
    dut.in_data.value = 0
    cocotb.start_soon(Clock(dut.clk, PERIOD_NS, unit="ns").start())
    for _ in range(3):
        await FallingEdge(dut.clk)
    dut.rst.value = 0

    msg = None
    for clock in range(N * 40):
        # Drive just after the falling edge. The engine samples on the rising edge.
        if msg is None and sent < N and not (gaps and gap_rng.randrange(3)):
            msg = message(rng, orders, sent + 1)
            dut.in_data.value = pack(*msg)
        dut.in_valid.value = msg is not None
        await ReadOnly()

        # The slot is written at the end of WRITE, so the book is readable one clock later.
        if check_book:
            assert read_orders(dut.manager.store) == books.popleft(), f"Book is wrong at clock {clock}"
        check_book = int(dut.manager.done.value) == 1

        assert int(dut.busy.value) == bool(waiting), f"busy is wrong at clock {clock}"

        if dut.done.value == 1:
            number, kind, start, error, expected = waiting.popleft()
            context = f"Seed {SEED}, order {number}"
            quote = (int(dut.best_bid.value), int(dut.best_ask.value),
                     int(dut.best_bid_valid.value), int(dut.best_ask_valid.value))
            assert int(dut.error.value) == error, context
            assert quote == expected, f"{context}, got {quote}, expected {expected}"
            assert clock - start == LATENCY + 1, f"{context} took {clock - start - 1} clocks"
            results.append([number, NAMES[kind], int(error), start, LATENCY])
            if len(results) == N:
                break

        if msg is not None and dut.in_ready.value == 1:
            sent += 1
            error = update(orders, *msg)
            waiting.append((sent, msg[0], clock, error, best_prices(orders)))
            books.append(dict(orders))
            msg = None

        await FallingEdge(dut.clk)
    else:
        raise AssertionError("Timed out")

    starts = [r[3] for r in results]
    if not gaps:
        assert all(b - a == INTERVAL for a, b in zip(starts, starts[1:])), "Missed a slot"

    with open(filename, "w", newline="") as f:
        writer = csv.writer(f)
        writer.writerow(["order", "command", "error", "accepted_clock", "latency"])
        writer.writerows(results)


@cocotb.test()
async def mixed(dut):
    """Good and bad orders, back to back"""
    await run_stream(dut, mixed_message, "mixed.csv")


@cocotb.test()
async def mixed_with_gaps(dut):
    """Same orders with random gaps"""
    await run_stream(dut, mixed_message, "gaps.csv", gaps=True)


@cocotb.test()
async def benchmark(dut):
    """Valid orders only, back to back"""
    await run_stream(dut, valid_message, "benchmark.csv")
