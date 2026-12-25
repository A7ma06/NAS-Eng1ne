"""Run every test with one command: python3 verification/run.py"""
import csv
from pathlib import Path
from subprocess import run

from cocotb_tools.runner import get_runner, get_results

ROOT = Path(__file__).resolve().parents[1]
BUILD = ROOT / "build" / "market"
MODULES = ["message_parser", "order_store", "order_manager", "bbo_engine", "market_top"]
RTL = [ROOT / "hw" / "rtl" / (name + ".sv") for name in MODULES]
MHZ = 200


def directed():
    # Small hand-written cases: fill the book, reuse a slot, reject bad orders, reset mid-order.
    binary = BUILD / "tb_market_top"
    built = run(["iverilog", "-g2012", "-s", "tb_market_top", "-o", binary,
                 *RTL, ROOT / "verification" / "tb_market_top.sv"], capture_output=True, text=True)
    if built.returncode:
        raise SystemExit(built.stderr)
    out = run(["vvp", binary], capture_output=True, text=True).stdout
    if "ALL MARKET_TOP BASIC TESTS PASSED" not in out:
        raise SystemExit(out)
    return out.count("PASS:")


def random_streams():
    runner = get_runner("icarus")
    runner.build(sources=RTL, hdl_toplevel="market_top", build_dir=BUILD, always=True,
                 log_file=BUILD / "build.log")
    result = runner.test(hdl_toplevel="market_top", test_module="test_market",
                         test_dir=BUILD, build_dir=BUILD, log_file=BUILD / "test.log")
    tests, failed = get_results(result)
    if tests != 3 or failed:
        raise SystemExit(f"Failed. See {BUILD / 'test.log'}")


def rows(name):
    with (BUILD / name).open() as f:
        return list(csv.DictReader(f))


if __name__ == "__main__":
    BUILD.mkdir(parents=True, exist_ok=True)
    print(f"{directed()} directed tests passed", flush=True)

    random_streams()
    checked = [row for name in ("mixed.csv", "gaps.csv", "benchmark.csv") for row in rows(name)]
    rejected = sum(int(row["error"]) for row in checked)
    print(f"{len(checked):,} random orders matched the Python book, "
          f"{rejected:,} of them correctly rejected")

    starts = [int(row["accepted_clock"]) for row in rows("benchmark.csv")]
    interval = (starts[-1] - starts[0]) / (len(starts) - 1)
    latency = {int(row["latency"]) for row in checked}
    assert len(latency) == 1
    clocks = latency.pop()
    print(f"Answer after {clocks} clocks every time, {clocks * 1000 / MHZ:.0f} ns at {MHZ} MHz")
    print(f"New order every {interval:g} clocks, {MHZ / interval:.1f} million orders/s at {MHZ} MHz")
