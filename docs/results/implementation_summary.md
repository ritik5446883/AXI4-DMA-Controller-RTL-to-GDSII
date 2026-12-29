# Recorded DMA ASIC implementation summary

Curated from the previously recorded final project report and Innovus area/power outputs. This summary is not a new tool run.

| Metric | Recorded result |
|---|---:|
| Process | 28 nm HPC+ |
| Timing view | TT, 0.9 V, 25 °C |
| Physical target | 1 GHz (1 ns period) |
| Setup WNS | +0.002 ns |
| Hold WNS | 0.000 ns (reported precision) |
| Setup/hold violating paths | 0 |
| TNS | 0 ns |
| Die area | 8,307.67 µm² |
| Non-filler instance area (reported total) | 5,047.056 µm² |
| Non-filler / total placed instances | 4,164 / 5,797 |
| Estimated post-layout power | 6.907669 mW |
| Clock sinks | 980 |
| Innovus DRC / connectivity violations | 0 / 0 |
| SDF path-delay annotation | 35.99% |
| SDF timing-check annotation | 96.71% |
| Combined setup/hold annotation | 100% |
| Post-layout functional tests | 6/6 passed |

Reported power is a tool estimate, not a measurement from fabricated silicon. Timing was demonstrated at a single typical corner. The recorded implementation retained two minimum metal-density violations and SDF warnings; antenna verification had incomplete library-data warnings. Full manufacturing signoff, foundry DRC/LVS and silicon measurement are outside this project's demonstrated scope.

See the [final project report](../FINAL_PROJECT_REPORT.md) and the recorded [regression](regression_summary.csv), [performance](dma_performance.csv) and synthesis sweep ([250–1000 MHz](synthesis_sweep_250_1000.csv), [1100–1500 MHz](synthesis_sweep_1100_1500.csv)) tables.
