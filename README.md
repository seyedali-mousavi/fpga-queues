# Deadline-aware output queues on FPGA

[Open the interactive replay](https://seyedali-mousavi.github.io/fpga-queues/) or save `index.html` and open it offline. No build step or external resources are required.

This repository isolates the **output transport** in *Deadline-Aware Output Queues for State-Preserving Recurrent Inference on FPGA*. Five synthetic traces drive four policies. A producer offers results without waiting for the sink. Each offer is delivered, expires, or is refused when full.

## What the board measured

Each row aggregates five runs of 924 eligible offers on a Zynq-7010, clocked at 100 MHz. The receiver accepts one result per ready cycle after a periodic stall. Both stall lengths use the same five seeds.

| Policy | On time at 82 µs | On time at 96 µs | Standalone LUTs | Standalone registers |
|:--|--:|--:|--:|--:|
| FIFO16 | 4,044 | 3,502 | 125 | 206 |
| Banked, 8 + 8 | 4,154 | 3,770 | 230 | 237 |
| EDF16 | 4,175 | 3,852 | 917 | 545 |
| FIFO32 | 4,198 | 3,949 | 130 | 209 |

At fixed capacity, the two banks and EDF increased timely delivery. With more logical storage, FIFO32 delivered every individually feasible result on these traces. Its twofold capacity used five more LUTs in the independently routed queue and one more LUT in the complete implementation. The full-design difference is specific to those routes.

## Reproduce the transport results

Use Python 3.9 or later with its standard library. Run these commands from the repository root with assertions enabled.

```sh
python replay.py
python service_control.py
```

The first command checks sent, urgent, normal, expiry and overflow counts in 340 rows. It checks all 320 FIFO depth rows against event-driven replay at fabric-cycle precision. It separately models FIFO32 at eight stall lengths. Only 82 and 96 µs were measured on the board for FIFO32. The second command changes only bank service order in the model and checks delivered ID sets. It also recovers the unbounded FIFO occupancy peaks.

To check the embedded JavaScript replay against the archived counts, use Node.js 18 or later.

```sh
node tests/check_page.cjs
```

For the optional RTL comparison, put the Vivado simulator tools on PATH. The verification was run with Vivado 2019.1. From the repository root, run

```sh
python tests/verify_rtl.py
```

The script creates a fresh directory named `transport-*` and checks every departure edge, ID, synthetic payload and final counter for four policies × five seeds × two stalls. All files in `rtl/` implement the same top-level port list. Compile one policy at a time. To route a queue out of context, copy its source to a new working directory as `scheduler.sv` and copy `rtl/route.tcl` alongside it. Run `vivado -mode batch -source route.tcl` there. The target is `xc7z010clg400-1` with a 10 ns clock. Resource use can change with tool version and settings.

## Evidence and timing conventions

| Path | Contents |
|:--|:--|
| `data/traces.json` | Five traces. Each offer contains the fabric cycle, occurrence ID, relative tick of deadline assignment, urgency flag and deadline offset in ticks. Payloads and raw input samples are excluded. |
| `data/observations.csv` | 40 primary board observations, 210 fixed-offset board observations and 90 stall-sweep rows transcribed from XSim after archived board equality checks. The source column distinguishes the last group. Thirty repeated variable-deadline controls are excluded from this table. |
| `data/depth.csv` | Cycle-model estimates for 32 FIFO depths, five seeds and two stalls. |
| `data/routes.json` | Post-route full-system and standalone utilization. The q_ fields and primitive counts describe standalone queues. Setup and hold are full-design slacks in ns. |

The deadline clock increments every 100 cycles. The RTL uses a 16-bit tick starting at 65,480, so every trace crosses wraparound. Model deadlines are unwrapped relative to that origin. The last permissible service cycle is `100 × (assignment tick + offset + 1) − 1`. The first is one edge after the offer. The sink is ready when `(cycle + phase) mod 17200 ≥ 100 × stall_us`. Bank ages advance per offer. Expiry is strict, so service within the deadline tick is timely.

A bank admits on the same edge as a publication. Space from a bank-head expiry is visible on the following edge. FIFO and EDF can reuse a slot on either retirement. EDF orders equal deadlines by arrival. A reserved interface field is retained to keep all RTL ports identical.

## Scope

The package reproduces queue behavior from timing metadata. The processor shell, estimator implementation, weights, payload reference and bitstreams are outside its scope. The integrated hardware measurements are archived observations. The state animation uses a pedagogical recurrence. It does not simulate the arithmetic of the estimator. Custom parameter settings are exploratory. The traces do not establish clinical performance, end-to-end acquisition latency or behavior on every transport link.

The [MIT license](LICENSE) applies to the files in this repository.
