# Native growth outputs

`04_` runs two method comparisons on the same `02_` batch:

- Zero-growth: treenetproc and dendRoAnalyst's `phase.zg()`.
- Stem-cycle: dendrometeR and dendRoAnalyst's `phase.sc()`.

Read each figure by tree/organ series across columns and native quantity across rows.

## Run

Select all three `package_outputs` and the comparison window in `process_period` in `00a_edit_settings.Rmd`. Use `process_series` to limit the series if needed. Run through `02_`, then `04_`. The date check does not enforce a growing season; review the native functions' assumptions, especially before gap filling. Check `processing_status.csv` and the native results before reading the figure. [Run order](../README.md#start-here)

Each series is trimmed to its observed endpoints within the selected period. Coverage can differ by series. The batch checks export settings and checkpoint hashes.

Review `02_package_inputs/format_status.csv` for package-specific input blocks. A blocked input stays in `processing_status.csv` with a `pd2env input formatting` message; it is not passed to the native function. Formatting failure for one series/package does not prevent other combinations from running. Figures retain all selected series and available native values, with unavailable outputs annotated in their panels.

## Processing outcomes

`processing_status.csv` keeps the existing `status` (`ok` or `failed`) and adds `outcome`, `step`, `n_output`, and `warnings`. `n_output` counts finite displayed native values; it is not a growth estimate. Warnings are saved per series/package, including warnings emitted before an error. Full error text remains in `message`.

| Outcome | Meaning |
|---|---|
| `completed` | Processing returned finite native output values; scientific QC is still required |
| `no_output` | Processing returned without error but no relevant finite output values |
| `workflow_blocked` | An explicit pd2env input, cadence, gap or review check stopped the route |
| `native_error` | A wrapped native package call raised an error; `step` identifies the call |
| `workflow_error` | Other pd2env preparation or output-handling code raised an error |

An input block is not evidence that a native function rejected the data. Declared quantity labels identify the intended output in empty panels; they do not supply missing values. Shared quantity labels are passed to `run_growth_tracks()` through its optional `quantities` argument. Rerun processing once to record these outcomes and labels; later plot-only changes can read the saved `results.rds`.

## Commands and outputs

| Track | Native commands | Quantity shown |
|---|---|---|
| treenetproc | `proc_L1()`, `proc_dendro_L2()` | `gro_yr`, cumulative growth within the calendar year, in micrometres |
| dendRoAnalyst, zero-growth | `dm.na.interpolation()`, `phase.zg()` without smoothing | `ZG_phase$GRO`, a running-maximum line on the selected input's baseline, in millimetres |
| dendRoAnalyst, stem-cycle | `dm.na.interpolation()`, `phase.sc()` without smoothing | Phase-3 `SC_cycle$Magnitude` at `End`, per-phase increments in millimetres |
| dendrometeR | Optional `fill_gaps()`, then `phase_def()` and `cycle_stats()` | Phase-3 `magnitude`, per-phase stem-radius increments in micrometres |

The zero-growth pair shows growth lines. The stem-cycle pair shows per-phase increments; native results also retain contraction and recovery phases, durations, and magnitudes. Cycle detection and boundaries can differ, so events are not matched one-to-one. Separate rows retain native units and baselines. An equivalent three-package cumulative-growth overlay remains unsupported. [dendRoAnalyst manual](https://cran.r-universe.dev/dendRoAnalyst/doc/manual.html) · [dendrometeR manual](https://cran.r-project.org/web/packages/dendrometeR/refman/dendrometeR.html)

The comparison uses automatic treenetproc L1/L2 and requires the actual TOMST T1 channel to survive L1. Use `03a_` for reviewed corrections and the export consumed by `05_`.

The treenetproc route passes observed timestamps directly to native L1 alignment, including irregular raw times. Its output grid is `reso`; the expected raw cadence remains a QA setting. The other comparison adapters retain their configured raw-grid checks. Raw off-grid findings still require review, and a completed native alignment does not establish scientific validity.

Gap filling is opt-in for dendRoAnalyst and dendrometeR. dendrometeR 1.1.1 raised a difftime error in `fill_gaps()` during a synthetic check. The batch records that failure. Use a gap-free window or address it through the package version. treenetproc uses its native L1 behavior and configured L2 `interpol`.

In dendrometeR 1.1.1 under R 4.5.2, `phase_def()` can also raise a logical-coercion error when multiple candidate maxima reach an internal scalar condition. This occurred on regular, gap-free inputs and is recorded as `native_error`. Support for the affected inputs remains unresolved; retain the native error rather than changing detection parameters solely to avoid it or patching package code.

## Saved files

`04_growth_comparison/zero_growth/` and `04_growth_comparison/stem_cycle/` each contain:

| File | Contents |
|---|---|
| `results.rds` | Native results, settings, package versions, checkpoint hashes, and display tables |
| `processing_status.csv` | Status, outcome, step, finite-output count, warnings and message for each series/package |
| `growth.csv` | Native values with series, method, time, output, unit, kind, and quantity labels |
| `comparison.csv`, `growth_comparison.png` | All available native values and a figure retaining every selected series |

Reruns replace the batch outputs. Other series continue if one series/package fails. A phase method with no phase-3 increments contributes no events and receives a `no_output` annotation. Figures use the requested window even when a series has shorter observed coverage. Standalone runners save to `03_dendRoAnalyst_output/` (zero-growth) and `03_dendrometeR_output/` (stem-cycle).

## Environmental inputs

`05_` joins treenetproc exports to FLUXNET. Planned native integrations are dendRoAnalyst's `read.climate()` and `dm_add_climate()`, and dendrometeR's `climate_seg()` after `cycle_stats()`.

The appended demonstrations in [03b](../03b_dendRoAnalyst.Rmd#package-demonstrations) and [03c](../03c_dendrometeR.Rmd#package-demonstrations) illustrate those native climate APIs with matching package datasets. They do not attach example climate to site observations, provide site results or complete the planned adapters. Extra daily statistics, growth fits, water-deficit indices and wavelet methods remain separate from the two `04_` comparisons.

## Validation

Run `source("tests/test_growth_comparison.R")` from the project root with all three tested package versions installed. The synthetic check covers two trees, `02_` exports, both comparisons, native values, timezones, plotting, gaps, and stale inputs. Full integration, rendering, and scientific review are pending.
