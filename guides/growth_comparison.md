# Native growth outputs

`04_` compares the saved results of the three independent `03_` routes for one batch.

- Zero-growth: treenetproc and dendRoAnalyst's `phase.zg()`.
- Stem-cycle: dendrometeR and dendRoAnalyst's `phase.sc()`.

The stacked figures show tree/organ series across columns and packages across rows. The zero-growth overlays show both packages together for one series at a time.

## Run

After `01c_` saves the full site record, save `process_series`, one continuous `process_period` and all three package formats in the private `02a_edit_data_selection.Rmd`. For a multi-year demonstration, choose two growing seasons and the intervening winter where site-wide QC supports that coverage. Run `02b_`, finish the `03a_` corrections section, save both methods in `03b_` and the result in `03c_`, then run `04_`. Review each method's assumptions before enabling gap filling and consult `processing_status.csv` for each outcome. [Run order](../README.md#start-here)

Each route retains its native timestamps and available coverage. Stage `04_` checks the saved site, time zone, selected series, period and checkpoint before writing either comparison. An incompatible or missing handoff names the producing stage to rerun.

Review `02_package_inputs/format_status.csv` for package-specific input blocks. A blocked input stays in `processing_status.csv` with a `pd2env input formatting` message; it is not passed to the native function. Formatting failure for one series/package does not prevent other combinations from running. The native figures retain all selected series and available native values, with unavailable outputs annotated in their panels.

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
| treenetproc | `proc_L1()`, `proc_dendro_L2()` | `gro_yr`, cumulative growth within the calendar year, in micrometers |
| dendRoAnalyst, zero-growth | `dm.na.interpolation()`, `phase.zg()` with optional smoothing | `ZG_phase$GRO`, a running-maximum line on the selected input's baseline, in millimeters |
| dendRoAnalyst, stem-cycle | `dm.na.interpolation()`, `phase.sc()` with optional smoothing | Phase-3 `SC_cycle$Magnitude` at `End`, per-phase increments in millimeters |
| dendrometeR | Optional `fill_gaps()`, then `phase_def()` and `cycle_stats()` | Phase-3 `magnitude`, per-phase stem-radius increments in micrometers |

Across January 1, treenetproc carries the running maximum forward while starting a new annual growth total. DendRoAnalyst's zero-growth line retains its input baseline throughout the period. Follow cleaned displacement, running maximum, annual growth and tree water deficit for a single series in the [reviewed treenetproc history](../03a_treenetproc.Rmd#read-the-reviewed-history-across-years).

The report figure, `zero_growth/growth_since_start.png`, compares treenetproc’s saved `max` and dendRoAnalyst’s `GRO` on one micrometer scale. For each tree or organ, pd2env subtracts each package’s own running maximum at the first shared timestamp with usable readings and finite maxima. The curves carry across January 1. Their endpoints give the estimates in `growth_change.csv` when at least two times are paired. The separate native zero-growth figure retains each package’s units, baseline and available coverage.

The [zero-growth overlays](../04_compare_growth.Rmd#zero-growth-overlays) put the same estimates on one panel per series. Purple ticks mark paired timestamps where the two packages differ, even when their final growth estimates agree. Stage 04 saves a PNG per series and a multipage PDF under `zero_growth/overlays/`.

The stem-cycle pair shows per-phase increments. Native results also retain contraction and recovery phases, durations and magnitudes. Cycle detection and boundaries can differ, so events are not matched one-to-one. An equivalent three-package cumulative-growth overlay remains unsupported. [dendRoAnalyst manual](https://cran.r-universe.dev/dendRoAnalyst/doc/manual.html) · [dendrometeR manual](https://cran.r-project.org/web/packages/dendrometeR/refman/dendrometeR.html)

Both treenetproc curves use the reviewed L2 for each successful series in `reviewed_batch.rds`. That record lists the file written by the correction pass and its checksum. An unchanged L2 is valid when the review required no correction. A failed correction produces a panel note, even when an older file for the series still exists. For files produced before the batch record was introduced, run `03a_` from alignment through corrections.

The treenetproc route passes the observed timestamps from its input directly to native L1 alignment on the `reso` grid. For newly processed inputs, `01b_` has already removed observations outside the configured raw cadence. Missing readings can still leave gaps. The other comparison adapters retain their configured raw-grid checks.

Choose gap filling and phase settings in the private `02c_edit_package_settings.Rmd`. By default, `03b_` uses dendRoAnalyst’s spline interpolation before both phase methods and leaves phase smoothing off. Stage `03c_` fills gaps and uses the native phase-detection and cycle-statistic defaults. When comparing increments, check the saved smoothing windows, peak and trough thresholds, and increment-onset rule. [Stage 02c starter](../templates/02c_edit_package_settings.Rmd)

With dendrometeR 1.1.1, a project-local copy of `fill_gaps()` converts the sampling interval to numeric hours before calculating readings per day. `04_` keeps each source’s settings, including the gap-filling function recorded by `03c_` for new runs. In `03a_`, treenetproc uses native L1 alignment and defaults to native L2 gap filling (`interpol = NULL`). The reviewed L2 flags identify filled readings. [CRAN error log](https://www.stats.ox.ac.uk/pub/bdr/donttest/dendrometeR.out)

In dendrometeR 1.1.1 under R 4.5.2, `phase_def()` can also raise a logical-coercion error when multiple candidate maxima reach an internal scalar condition. This occurred on regular, gap-free inputs and is recorded as `native_error`. Support for the affected inputs remains unresolved; retain the native error rather than changing detection parameters solely to avoid it or patching package code.

## Numerical comparisons

Stage `04_` reports three descriptive comparisons per tree/organ series. The growth and water-deficit tables use exact timestamp matches with finite processed displacement in both routes. Saved values can reflect each package’s cleaning and gap filling. Numerical differences describe agreement between the two methods.

| Table | Quantities and direction |
|---|---|
| `zero_growth/growth_change.csv` | Increase in each native running maximum from the first to the last shared finite maximum, in µm. Includes the two timestamps, number of pairs and treenetproc minus dendRoAnalyst. At least two timestamps are required. |
| `zero_growth/twd_difference.csv` | Mean signed and mean absolute differences between the native TWD values, in µm, with the number of finite timestamp pairs. Positive signed values indicate a larger deficit from treenetproc. |
| `stem_cycle/increment_summary.csv` | Each package’s count of phase-3 events ending in the common observation window and the median of their finite magnitudes in µm. Includes the shared bounds and the differences in count and median, both dendRoAnalyst minus dendrometeR. |

Each row records the two saved processing outcomes. A blank difference indicates insufficient paired data. In the stem-cycle table, zero means a successful method detected no events ending in the shared window. A failed method leaves the paired event statistics blank; its saved outcome identifies the failure.

## Saved files

`04_growth_comparison/zero_growth/` and `04_growth_comparison/stem_cycle/` each contain:

| File | Contents |
|---|---|
| `results.rds` | Native results, settings, package versions, checkpoint hashes, and display tables |
| `processing_status.csv` | Status, outcome, step, finite-output count, warnings and message for each series/package |
| `growth.csv` | Native values with series, method, time, output, unit, kind, and quantity labels |
| `comparison.csv`, `growth_comparison.png` | All available native values and a figure retaining every selected series |

Open `stem_cycle/growth_comparison.png` to see when dendRoAnalyst and dendrometeR detected growth over the full study period. Each point marks the end of one increment. The two package rows share a time axis and show magnitude in their own units.

In the [stem-cycle overlays](../04_compare_growth.Rmd#stem-cycle-overlays), both packages share a panel. The count plot steps up at each native increment end. Its lower strip marks timestamps where exactly one package labeled an increment in purple and missing phase labels in gray. The magnitude plot places each finite increment at its own end time in micrometers. Counts and medians use the same events as `increment_summary.csv`. The PNGs and combined PDF are in `stem_cycle/overlays/`.

Stage 04 also saves two PDFs made by the packages' plotting functions. In `zero_growth/native_zero_growth.pdf`, treenetproc shows its cleaning diagnostics, tree water deficit and annual growth. The dendRoAnalyst plot shows its running maximum and water deficit, with axis labels in micrometers. The native plots set their own limits. In `stem_cycle/native_stem_phases.pdf`, each tree has a page with the two native phase plots side by side. The same colors identify contraction, expansion and increment. The date and displacement limits match within each pair, and both vertical axes show millimeters. [Stage 04 native plots](../04_compare_growth.Rmd#native-zero-growth-plots)

Reruns replace the batch outputs. Other series continue if one series/package fails. A phase method with no phase-3 increments contributes no events and receives a `no_output` annotation. Figures use the requested window even when a series has shorter observed coverage. `03b_` writes `03_dendRoAnalyst_output/results.rds` for zero-growth and `03_dendRoAnalyst_output/stem_cycle/results.rds` for stem cycles. `03c_` writes `03_dendrometeR_output/results.rds`. Each includes the native objects, displayed values and series outcomes.

## Environmental inputs

`05b_` joins treenetproc exports to FLUXNET. The optional [03b phase-weather section](../03b_dendRoAnalyst.Rmd#phase-weather) uses `read.climate()` and `dm_add_climate()` to summarize tower air temperature, vapor pressure deficit and relative humidity. It checks precipitation coverage across each phase and withholds totals when a wet half-hour crosses a boundary. The [03c precipitation view](../03c_dendrometeR.Rmd#precipitation-context) links each native observation to its enclosing half-hour and stores each measured amount once. Native `climate_seg()` requires environmental observations covering every required timestamp.

The appended demonstrations in [03b](../03b_dendRoAnalyst.Rmd#package-demonstrations) and [03c](../03c_dendrometeR.Rmd#package-demonstrations) illustrate native climate APIs with paired package datasets. Extra daily statistics, growth fits, water-deficit indices and wavelet methods remain separate from the two `04_` comparisons.

## Validation

Full validation of the saved-route handoff is pending. Compare each plotted timestamp and value to its source after completing the three standalone runs, including a reviewed treenetproc correction when one exists. The historical comparison check exercises the earlier processing interface.
