# Pipelined FIR ASIC Design

Four-tap symmetric FIR low-pass filter implemented in SystemVerilog and taken through synthesis, physical design and verification in 45 nm CMOS at a 300 MHz target clock.

## Architecture

- Three-stage pipeline with symmetric pre-addition, shift-and-add multiplication by three, and final addition and normalization.
- Signed 8-bit samples; coefficients [1, 3, 3, 1]/8.
- MATLAB golden model and self-checking testbench covering eight stimulus patterns.

## Recorded project results

| Metric | Result |
|---|---:|
| RTL simulation | 716/716 matched |
| Functional GLS | 716/716 matched |
| SDF timing GLS | 716/716 matched |
| Post-synthesis WNS | -19 ps |
| Post-route setup slack | +958 ps |
| Post-route hold slack | +38 ps |
| Post-route LEC | 85 equivalent, 0 non-equivalent |
| Synthesized cell area | 1109.790 µm² |
| Estimated synthesis power | 210.999 µW |
| Scan chain length | 73 |
| Antenna violations | 0 |

## Implementation flow

MATLAB → SystemVerilog RTL → Cadence Xcelium → Genus synthesis → Innovus floorplanning, placement, CTS and routing → functional and SDF gate-level simulation → Conformal LEC.

## Engineering challenges

Resolved bit-width equivalence issues, corrected four Metal1 shorts by rerouting affected nets, and investigated timing and physical verification results.

## Verification scope

Results are recorded in the project presentation, not independently rerun for this repository. LVS was not performed; full final DRC and LVS remain necessary before tape-out. Proprietary PDK and technology libraries are excluded.

Source files and layout screenshots are pending upload.
