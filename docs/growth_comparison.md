# Native growth outputs

`04_` runs two method comparisons on the same `02_` batch:

- Zero-growth: treenetproc and dendRoAnalyst's `phase.zg()`.
- Stem-cycle: dendrometeR and dendRoAnalyst's `phase.sc()`.

Read each figure by tree/organ series across columns and native quantity across rows.

## Run

Select all three `package_outputs` and one growing season in `process_period` in `settings_local.R`. Use `process_series` to limit the series if needed. Run through `02_`, then `04_`. Check `processing_status.csv` and the native results before reading the figure. [Run order](../README.md#start-here)

Each series is trimmed to its observed endpoints within the selected period. Coverage can differ by series. The batch checks export settings and checkpoint hashes.

Review `02_package_inputs/format_status.csv` for package-specific input blocks. A blocked input stays in `processing_status.csv` with a `pd2env input formatting` message; it is not passed to the native function. Formatting failure for one series/package does not prevent other combinations from running. The current comparison figure still includes only paired successes.

## Commands and outputs

| Track | Native commands | Quantity shown |
|---|---|---|
| treenetproc | `proc_L1()`, `proc_dendro_L2()` | `gro_yr`, cumulative growth within the calendar year, in micrometres |
| dendRoAnalyst, zero-growth | `dm.na.interpolation()`, `phase.zg()` without smoothing | `ZG_phase$GRO`, a running-maximum line on the selected input's baseline, in millimetres |
| dendRoAnalyst, stem-cycle | `dm.na.interpolation()`, `phase.sc()` without smoothing | Phase-3 `SC_cycle$Magnitude` at `End`, per-phase increments in millimetres |
| dendrometeR | Optional `fill_gaps()`, then `phase_def()` and `cycle_stats()` | Phase-3 `magnitude`, per-phase stem-radius increments in micrometres |

The zero-growth pair shows growth lines. The stem-cycle pair shows per-phase increments; native results also retain contraction and recovery phases, durations, and magnitudes. Cycle detection and boundaries can differ, so events are not matched one-to-one. Separate rows retain native units and baselines. An equivalent three-package cumulative-growth overlay remains unsupported. [dendRoAnalyst manual](https://cran.r-universe.dev/dendRoAnalyst/doc/manual.html) · [dendrometeR manual](https://cran.r-project.org/web/packages/dendrometeR/refman/dendrometeR.html)

The comparison uses automatic treenetproc L1/L2 and requires the actual TOMST T1 channel to survive L1. Use `03a_`–`03d_` for reviewed corrections and the export consumed by `05_`.

Gap filling is opt-in for dendRoAnalyst and dendrometeR. dendrometeR 1.1.1 raised a difftime error in `fill_gaps()` during a synthetic check. The batch records that failure. Use a gap-free window or address it through the package version. treenetproc uses its native L1 behavior and configured L2 `interpol`.

## Saved files

`04_growth_comparison/zero_growth/` and `04_growth_comparison/stem_cycle/` each contain:

| File | Contents |
|---|---|
| `results.rds` | Native results, settings, package versions, checkpoint hashes, and display tables |
| `processing_status.csv` | Result and message for each series/package |
| `growth.csv` | Native values with series, method, time, output, unit, kind, and quantity labels |
| `comparison.csv`, `growth_comparison.png` | Native values and figure for series where both packages succeeded |

Reruns replace the batch outputs. Other series continue if one series/package fails. A phase method with no phase-3 increments contributes no events. Standalone runners save to `03_dendRoAnalyst_output/` (zero-growth) and `03_dendrometeR_output/` (stem-cycle).

## Environmental inputs

`05_` joins treenetproc exports to FLUXNET. Planned native integrations are dendRoAnalyst's `read.climate()` and `dm_add_climate()`, and dendrometeR's `climate_seg()` after `cycle_stats()`.

## Validation

Run `source("tests/test_growth_comparison.R")` from the project root with all three tested package versions installed. The synthetic check covers two trees, `02_` exports, both comparisons, native values, timezones, plotting, gaps, and stale inputs. Full integration, rendering, and scientific review are pending.
