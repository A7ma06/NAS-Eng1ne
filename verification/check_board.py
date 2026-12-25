"""Check the capture from the real board: python3 verification/check_board.py [capture.csv]"""
import csv
import sys
from pathlib import Path
from subprocess import run

from order_book import update, best_prices

ROOT = Path(__file__).resolve().parents[1]
BUILD = ROOT / "build" / "board_sim"
ENGINE = ["message_parser", "order_store", "order_manager", "bbo_engine", "market_top"]
REF = 1 << 5  # Toggles every 16 board clocks


def load(path):
    # accepted, done, best bid, best ask, details
    with open(path) as f:
        return [tuple(int(x, 16) for x in row[3:8]) for row in list(csv.reader(f))[2:]]


def simulate():
    BUILD.mkdir(parents=True, exist_ok=True)
    sources = [ROOT / "hw/rtl" / f"{name}.sv" for name in ENGINE]
    sources += [ROOT / "hw/board/replay48.sv", ROOT / "hw/board/board_top.sv",
                ROOT / "verification/tb_board.sv"]
    built = run(["iverilog", "-g2012", "-s", "tb_board", "-o", "tb_board", *sources],
                cwd=BUILD, capture_output=True, text=True)
    if built.returncode:
        raise SystemExit(built.stderr)
    out = run(["vvp", "tb_board"], cwd=BUILD, capture_output=True, text=True).stdout
    if "BOARD TEST PASSED" not in out:
        raise SystemExit(out)
    return load(BUILD / "board_sim.csv")


if __name__ == "__main__":
    path = sys.argv[1] if len(sys.argv) > 1 else ROOT / "docs/board/capture.csv"
    board = load(path)

    # Feed the captured orders to the Python book and compare each captured answer.
    accepted = [i for i, s in enumerate(board) if s[0]]
    done = [i for i, s in enumerate(board) if s[1]]
    assert len(accepted) == len(done) == 48, "Expected 48 orders and 48 answers"
    orders, rejected = {}, 0
    for start, end in zip(accepted, done):
        word = board[start][4] >> 12
        error = update(orders, word >> 126, word >> 86 & 0xffffffff, word >> 54 & 0xffffffff,
                       word >> 22 & 0xffffffff, word & 1)
        _, _, bid, ask, flags = board[end]
        assert (bid, ask, bool(flags & 2), bool(flags & 4)) == best_prices(orders), f"Sample {end}"
        assert bool(flags & 1) == error, f"Sample {end}"
        # The ILA sees the answer one clock after the engine shows it.
        assert end - start == 8, f"Sample {end}"
        rejected += error
    print(f"Board: 48 orders matched the Python book, {rejected} of them correctly rejected, "
          f"7 clocks every time")

    edges = [i for i in range(1, len(board)) if (board[i][4] ^ board[i - 1][4]) & REF]
    gaps = {b - a for a, b in zip(edges, edges[1:])}
    assert gaps == {32}, f"Expected 32 samples per 16 board clocks, got {gaps}"
    print("Board: clock runs at 2x the 100 MHz oscillator, so 200 MHz")

    sim = simulate()
    same = sum(a[:4] == b[:4] and a[4] & ~REF == b[4] & ~REF for a, b in zip(board, sim))
    assert same == len(board) == len(sim), f"Only {same} samples matched"
    print(f"Board: all {same:,} captured samples matched simulation")
