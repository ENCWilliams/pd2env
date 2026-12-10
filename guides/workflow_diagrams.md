# Workflow diagrams

The shared review ends in independent package inputs at `02b_`. Researchers can use these files directly, run individual packages, or compare their saved results in `04_`. The optional FLUXNET merge uses the reviewed treenetproc export from `03a_`. The diagrams describe the current implementation. Full integration and scientific validation remain open. [Run order](../README.md#choose-what-to-run-next) · [Generated files](output_folders.md)

The overview and detailed workflow fit a portrait US Letter page. Each stage figure fits within half a page with room for a caption. The PNGs are exported at 300 dpi.

<a id="appendix-a--workflow-overview"></a>

## Workflow overview

```mermaid
%%{init: {"theme":"base","themeVariables":{"primaryColor":"#E3F1E3","primaryTextColor":"#163F29","primaryBorderColor":"#547C60","lineColor":"#3C6549","edgeLabelBackground":"#FFFFFF","fontFamily":"Arial","fontSize":"18px"},"htmlLabels":false,"flowchart":{"htmlLabels":false,"useMaxWidth":false,"diagramPadding":12,"wrappingWidth":450,"nodeSpacing":18,"rankSpacing":21,"padding":10,"curve":"linear"}}}%%
flowchart TD
    accTitle: pd2env workflow overview
    site["00a–00b · Set up the site<br/>Check the clock and deployment records"] --> raw["01a–01c · Review the raw downloads<br/>Resolve file choices, reconcile readings and review each series"]
    raw --> export["02a–02b · Choose series and dates<br/>Export the selected package inputs"]:::out
    export --> settings["02c · Set options for each package"]
    settings --> tree["03a · treenetproc<br/>Growth and water deficit"]
    settings --> analyst["03b · dendRoAnalyst<br/>Zero growth and stem cycles"]
    settings --> meter["03c · dendrometeR<br/>Stem cycles"]
    tree --> cmp["04 · Compare the<br/>saved package results"]:::out
    analyst --> cmp
    meter --> cmp
    tree -.-> flux["05a–05b · Optional<br/>Join reviewed points<br/>to FLUXNET"]:::out
    classDef out fill:#D0E8D3,stroke:#375E44,stroke-width:2px,color:#143C25
```

[Download the workflow overview (PNG)](figures/workflow_overview.png)

<a id="appendix-b--detailed-workflow"></a>

## Detailed workflow

```mermaid
%%{init: {"theme":"base","themeVariables":{"primaryColor":"#E3F1E3","primaryTextColor":"#163F29","primaryBorderColor":"#547C60","lineColor":"#3C6549","edgeLabelBackground":"#FFFFFF","fontFamily":"Arial","fontSize":"18px"},"htmlLabels":false,"flowchart":{"htmlLabels":false,"useMaxWidth":false,"diagramPadding":12,"wrappingWidth":450,"nodeSpacing":18,"rankSpacing":21,"padding":10,"curve":"linear"}}}%%
flowchart TD
    accTitle: How readings move through pd2env
    config["00a · Set site inputs and clock<br/>00b · Check settings and deployment dates"] --> files["01a · Verify sensor identity and select downloads"]
    files --> raw["01b · Filter and reconcile by sensor<br/>Assign retained readings to tree and organ"]
    raw --> qc["01c · Review signals, coverage and gaps<br/>Save all reviewed series"]
    qc --> fmt["02a · Select series, dates and packages<br/>02b · Export each requested input"]:::out
    fmt --> opts["02c · Save package-specific settings"]
    opts --> t["03a · treenetproc<br/>Align displacement and T1<br/>Clean and review"]
    opts --> a["03b · dendRoAnalyst<br/>Prepare both phase methods"]
    opts --> d["03c · dendrometeR<br/>Check the grid<br/>Detect stem cycles"]
    t --> zg["04 · Zero growth<br/>Compare growth and<br/>paired water deficits"]
    a --> zg
    a --> sc["04 · Stem cycles<br/>Compare event counts and<br/>sizes over shared dates"]
    d --> sc
    zg --> copy["Save figures, tables, settings and outcomes"]:::out
    sc --> copy
    t -.-> merge["05a · Select points,<br/>fields and dates<br/>05b · Join reviewed points<br/>to tower intervals"]:::out
    classDef out fill:#D0E8D3,stroke:#375E44,stroke-width:2px,color:#143C25
```

[Download the stage-by-stage workflow (PNG)](figures/workflow_by_stage.png)

All three packages start with the same reviewed readings from `01c_`. For a comparison, choose a common continuous period after site-wide QC. Where coverage supports it, two growing seasons and the intervening winter allow review across January 1. Stage `04_` checks that the three saved batches agree and preserves each method’s units, timestamps and processing outcomes, including empty or failed series. The stem-cycle figure shows the end time of each increment over the study period. [Comparison quantities and outputs](growth_comparison.md)

The same half-hourly FLUXNET file can supply supporting weather views. In `01c_`, precipitation provides context for raw signals, and optional daily means and a half-hour scatterplot compare tower air with sensor T1 before processing. In `03b_`, tower air temperature, vapor pressure deficit, relative humidity and precipitation can be summarized for saved phases. In `03c_`, each observation can be linked to its original precipitation interval. The optional native demonstrations at the end of the package notebooks use separate objects and run manually. Their execution and final site validation remain pending.

## Save the site settings

```mermaid
%%{init: {"theme":"base","themeVariables":{"primaryColor":"#E3F1E3","primaryTextColor":"#163F29","primaryBorderColor":"#547C60","lineColor":"#3C6549","edgeLabelBackground":"#FFFFFF","fontFamily":"Arial","fontSize":"18px"},"htmlLabels":false,"flowchart":{"htmlLabels":false,"useMaxWidth":false,"diagramPadding":12,"wrappingWidth":450,"nodeSpacing":18,"rankSpacing":21,"padding":10,"curve":"linear"}}}%%
flowchart TD
    accTitle: 00a · Edit site settings
    site["Enter the site ID and fixed UTC offset"] --> inputs["Locate raw downloads, supporting files<br/>and the deployment CSV"]
    inputs --> cadence["Set the recording interval and retained flags<br/>Default: 15 minutes and flag 0"]
    inputs --> opt["For weather or merging, select the FLUXNET file<br/>and the interval start or end"]
    cadence --> save["Save the private 00a notebook for setup"]:::out
    opt --> save
    classDef out fill:#D0E8D3,stroke:#375E44,stroke-width:2px,color:#143C25
```

Save the private settings before setup. Each site supplies its own fixed UTC offset. [Site settings starter](../templates/00a_edit_site_settings.Rmd) · [Stage figure (PNG)](figures/00a_site_settings.png)

## Load and check the site configuration

```mermaid
%%{init: {"theme":"base","themeVariables":{"primaryColor":"#E3F1E3","primaryTextColor":"#163F29","primaryBorderColor":"#547C60","lineColor":"#3C6549","edgeLabelBackground":"#FFFFFF","fontFamily":"Arial","fontSize":"18px"},"htmlLabels":false,"flowchart":{"htmlLabels":false,"useMaxWidth":false,"diagramPadding":12,"wrappingWidth":450,"nodeSpacing":18,"rankSpacing":21,"padding":10,"curve":"linear"}}}%%
flowchart TD
    accTitle: 00b · Load and check settings
    load["Load starter defaults and private 00a settings"] --> clock["Check the clock, recording interval,<br/>retained flags and FLUXNET anchor"]
    clock --> deploy{"Deployment CSV<br/>path supplied?"}
    deploy -->|Yes| dates["Read the CSV and check for overlapping dates<br/>by sensor and by tree and organ"]
    deploy -->|No · NULL| inspect["01a can inspect downloads<br/>01b needs deployment records"]
    dates -->|Missing file or overlap| fix["Correct the path or deployment dates<br/>and rerun setup"]
    dates -->|Valid| ready["Use deployment dates and standard output paths"]:::out
    classDef out fill:#D0E8D3,stroke:#375E44,stroke-width:2px,color:#143C25
```

If deployment dates overlap, setup identifies the rows to review. [Setup notebook](../00b_load_and_check_settings.Rmd) · [Stage figure (PNG)](figures/00b_validate_settings.png)

## Verify download identity and select exports

```mermaid
%%{init: {"theme":"base","themeVariables":{"primaryColor":"#E3F1E3","primaryTextColor":"#163F29","primaryBorderColor":"#547C60","lineColor":"#3C6549","edgeLabelBackground":"#FFFFFF","fontFamily":"Arial","fontSize":"18px"},"htmlLabels":false,"flowchart":{"htmlLabels":false,"useMaxWidth":false,"diagramPadding":12,"wrappingWidth":450,"nodeSpacing":18,"rankSpacing":21,"padding":10,"curve":"linear"}}}%%
flowchart TD
    accTitle: 01a · Verify and select downloads
    evidence["Check download records, same-date files and sensor histories"] --> open{"Open case?"}
    open -->|Filename sensor| sensor["Check this file’s sensor number<br/>Approve it or exclude the file"]
    open -->|Same-date files| group["Compare readings and lost coverage<br/>Keep one file or exclude the group"]
    sensor --> choice{"Save?"}
    group --> choice
    choice -->|0 · Defer| open
    choice -->|Confirm| review["Save the decision and update the menu"]
    review --> open
    open -->|None| save["Complete the<br/>01b manifest"]:::out
    classDef out fill:#D0E8D3,stroke:#375E44,stroke-width:2px,color:#143C25
```

Clear selections can be copied while other cases are open. The manifest stays empty until all required decisions are settled. [TOMST file format](../01a_resolve_same_date_duplicates.Rmd#inventory) · [File-selection rules](../01a_resolve_same_date_duplicates.Rmd#same-date-copies-and-containment) · [Stage figure (PNG)](figures/01a_download_identity.png)

## Reconcile readings and assign deployments

```mermaid
%%{init: {"theme":"base","themeVariables":{"primaryColor":"#E3F1E3","primaryTextColor":"#163F29","primaryBorderColor":"#547C60","lineColor":"#3C6549","edgeLabelBackground":"#FFFFFF","fontFamily":"Arial","fontSize":"18px"},"htmlLabels":false,"flowchart":{"htmlLabels":false,"useMaxWidth":false,"diagramPadding":12,"wrappingWidth":450,"nodeSpacing":18,"rankSpacing":21,"padding":10,"curve":"linear"}}}%%
flowchart TD
    accTitle: 01b · Reconcile readings and assign deployments
    raw["Set aside earlier files fully repeated in a later download<br/>Check clock and index changes in source order"] --> filter["Remove off-grid rows, then unwanted flags<br/>Apply sensor-start and download-date limits"]
    filter --> dup["Within a file, prefer flag 0 at ties and collapse exact copies<br/>Keep original indices and source rows"]
    dup --> older["Start with the latest eligible download per sensor<br/>Use older records only at missing timestamps"]
    older --> tie["Compare whole readings at each candidate time<br/>Use flag, time-zone and sensor-code evidence"]
    tie -->|Resolved| out["Assign to a dated tree and organ<br/>Save series and exclusions"]:::out
    tie -->|Measurement conflict| gap["Omit that time and report the loss by sensor"]
    tie -->|Unresolved metadata| stop["Stop for review"]
    classDef out fill:#D0E8D3,stroke:#375E44,stroke-width:2px,color:#143C25
```

The final optional section of `01b_` compares duplicates and gaps in each download before and after applying the `00a_` flag selection. A timestamp drops out if none of its readings has a selected flag. [01b_reconcile_downloads.png](figures/01b_reconcile_downloads.png) · [Reconciliation rules](../01b_merge_full_series.Rmd#resolve-agreement-and-report-remaining-ties)

<a id="decide-what-enters-the-qc-checkpoint"></a>

## Which readings does 01c save?

```mermaid
%%{init: {"theme":"base","themeVariables":{"primaryColor":"#E3F1E3","primaryTextColor":"#163F29","primaryBorderColor":"#547C60","lineColor":"#3C6549","edgeLabelBackground":"#FFFFFF","fontFamily":"Arial","fontSize":"18px"},"htmlLabels":false,"flowchart":{"htmlLabels":false,"useMaxWidth":false,"diagramPadding":12,"wrappingWidth":450,"nodeSpacing":18,"rankSpacing":21,"padding":10,"curve":"linear"}}}%%
flowchart TD
    accTitle: 01c · Review the full site record
    read["Read every tree and organ listed by 01b"] --> meta["Check metadata, retained flags,<br/>sensor ranges and readings at the instrument limit"]
    meta --> traces["Plot precipitation between displacement and T1 when available<br/>Distinguish positive totals, zero and missing data<br/>Review annual coverage, flat periods and gaps"]
    weather["Optional tower precipitation<br/>Read the full span plus one day at each end"] -.-> traces
    traces --> save["Save full histories with displacement or T1<br/>List eligible series for 02a"]:::out
    classDef out fill:#D0E8D3,stroke:#375E44,stroke-width:2px,color:#143C25
```

By default, the saved readings have error flag 0. The full-record overview shows raw displacement and sensor T1 on separate scales for one tree/organ per PDF page, with the tower precipitation strip between the traces. Save the study series and package period after this site-wide review. [01c_precleaning_decisions.png](figures/01c_precleaning_decisions.png) · [Precleaned data files](precleaned_data_and_package_inputs.md)

## Choose the study series and dates

```mermaid
%%{init: {"theme":"base","themeVariables":{"primaryColor":"#E3F1E3","primaryTextColor":"#163F29","primaryBorderColor":"#547C60","lineColor":"#3C6549","edgeLabelBackground":"#FFFFFF","fontFamily":"Arial","fontSize":"18px"},"htmlLabels":false,"flowchart":{"htmlLabels":false,"useMaxWidth":false,"diagramPadding":12,"wrappingWidth":450,"nodeSpacing":18,"rankSpacing":21,"padding":10,"curve":"linear"}}}%%
flowchart TD
    accTitle: 02a · Choose the study data
    qc["Start with the series IDs printed by 01c"] --> series["Choose tree and organ series<br/>Default: all with reviewed readings"]
    series --> period["Use the full record for standalone processing,<br/>or enter start and end dates"]
    period --> format["Choose the package formats<br/>04 needs all three and an explicit common period"]
    format --> save["Save the private selections and run 02b"]:::out
    classDef out fill:#D0E8D3,stroke:#375E44,stroke-width:2px,color:#143C25
```

Changing series, dates or formats starts again at `02b_`. The full histories saved by `01c_` remain available. [Data selection starter](../templates/02a_edit_data_selection.Rmd) · [Stage figure (PNG)](figures/02a_study_selection.png)

## Format three independent package inputs

```mermaid
%%{init: {"theme":"base","themeVariables":{"primaryColor":"#E3F1E3","primaryTextColor":"#163F29","primaryBorderColor":"#547C60","lineColor":"#3C6549","edgeLabelBackground":"#FFFFFF","fontFamily":"Arial","fontSize":"18px"},"htmlLabels":false,"flowchart":{"htmlLabels":false,"useMaxWidth":false,"diagramPadding":12,"wrappingWidth":450,"nodeSpacing":18,"rankSpacing":21,"padding":10,"curve":"linear"}}}%%
flowchart TD
    accTitle: 02b · Format independent package inputs
    qc["Apply the 02a series and dates to the reviewed 01c readings"] --> formats["Build each requested package input independently"]
    formats --> t["treenetproc<br/>Long table at observed times<br/>Displacement in µm and T1 in °C"]
    formats --> a["dendRoAnalyst<br/>Wide table at observed times<br/>Displacement in mm"]
    formats --> d["dendrometeR<br/>Wide recording grid in µm<br/>Missing readings marked NA"]
    t --> save["Save inputs, coverage and formatting outcomes<br/>Use the exports directly or continue to package processing"]:::out
    a --> save
    d --> save
    classDef out fill:#D0E8D3,stroke:#375E44,stroke-width:2px,color:#143C25
```

The dendrometeR export reports grid incompatibilities by series. For the final comparison, run all three packages on the same selection. [02b_package_input_split.png](figures/02b_package_input_split.png) · [Package-input formats](precleaned_data_and_package_inputs.md#package-formatting)

## Choose the package settings

```mermaid
%%{init: {"theme":"base","themeVariables":{"primaryColor":"#E3F1E3","primaryTextColor":"#163F29","primaryBorderColor":"#547C60","lineColor":"#3C6549","edgeLabelBackground":"#FFFFFF","fontFamily":"Arial","fontSize":"18px"},"htmlLabels":false,"flowchart":{"htmlLabels":false,"useMaxWidth":false,"diagramPadding":12,"wrappingWidth":450,"nodeSpacing":18,"rankSpacing":21,"padding":10,"curve":"linear"}}}%%
flowchart TD
    accTitle: 02c · Choose package settings
    set["Edit the private settings for the routes you plan to run"] --> t["treenetproc<br/>Grid, cleaning thresholds,<br/>interpolation and review plots"]
    set --> a["dendRoAnalyst<br/>Spline filling on by default<br/>Smoothing off for both methods"]
    set --> d["dendrometeR<br/>Gap filling on by default<br/>Phase and cycle settings"]
    t --> save["Save 02c and run the corresponding 03 notebooks<br/>Each records the settings it used"]:::out
    a --> save
    d --> save
    classDef out fill:#D0E8D3,stroke:#375E44,stroke-width:2px,color:#143C25
```

Each package controls its own gap handling. The treenetproc processing grid defaults to the instrument cadence. [Package settings starter](../templates/02c_edit_package_settings.Rmd) · [Stage figure (PNG)](figures/02c_package_settings.png)

## Review treenetproc corrections

```mermaid
%%{init: {"theme":"base","themeVariables":{"primaryColor":"#E3F1E3","primaryTextColor":"#163F29","primaryBorderColor":"#547C60","lineColor":"#3C6549","edgeLabelBackground":"#FFFFFF","fontFamily":"Arial","fontSize":"18px"},"htmlLabels":false,"flowchart":{"htmlLabels":false,"useMaxWidth":false,"diagramPadding":12,"wrappingWidth":450,"nodeSpacing":18,"rankSpacing":21,"padding":10,"curve":"linear"}}}%%
flowchart TD
    accTitle: 03a · Process and review treenetproc series
    input["Align displacement and sensor T1 together with proc_L1()"] --> clean["Clean with proc_dendro_L2() using the chosen interpolation<br/>Use sensor T1 for frost screening when available"]
    clean --> review["Compare L1, cleaned L2 and flags<br/>Inspect individual dates as needed"]
    review -->|Correction needed| reg["Record a delete or force action with dates and reason<br/>Apply the registry and review the result"]
    review -->|Accept L2| save["Save successful reviewed series and batch outcomes"]:::out
    reg --> save
    save --> compare["04 · Growth and tree water deficit"]
    save -.-> merge["Full-resolution export for the optional 05b merge"]
    classDef out fill:#D0E8D3,stroke:#375E44,stroke-width:2px,color:#143C25
```

A native `reverse` action requires separate review using the current correction ID. The registry accepts `delete` and `force`. The reviewed-history figure shows cleaned displacement, the running maximum, annual growth and tree water deficit across years. [03a_treenetproc_review.png](figures/03a_treenetproc_review.png) · [Correction decisions](../03a_treenetproc.Rmd#manual-corrections)

## Process dendRoAnalyst zero growth and stem cycles

```mermaid
%%{init: {"theme":"base","themeVariables":{"primaryColor":"#E3F1E3","primaryTextColor":"#163F29","primaryBorderColor":"#547C60","lineColor":"#3C6549","edgeLabelBackground":"#FFFFFF","fontFamily":"Arial","fontSize":"18px"},"htmlLabels":false,"flowchart":{"htmlLabels":false,"useMaxWidth":false,"diagramPadding":12,"wrappingWidth":450,"nodeSpacing":18,"rankSpacing":21,"padding":10,"curve":"linear"}}}%%
flowchart TD
    accTitle: 03b · Run dendRoAnalyst
    input["Read the 02b displacement input in mm<br/>Build the recording grid with dm.na.interpolation()"] --> prep["Spline-fill gaps by default or leave readings missing<br/>Both methods use the prepared series"]
    prep --> zg["phase.zg() · Zero growth<br/>Running maximum and tree water deficit"]
    prep --> sc["phase.sc() · Stem cycles<br/>Phase-3 increment size and end time"]
    zg --> save["Save native results and per-series outcomes for 04"]:::out
    sc --> save
    save -.-> weather["Optional · Summarize tower weather over saved phases"]
    classDef out fill:#D0E8D3,stroke:#375E44,stroke-width:2px,color:#143C25
```

With filling off, zero-growth labeling can resume after a gap. In the unsmoothed stem-cycle method, the first missing reading can leave later phases unassigned. [dendRoAnalyst notebook](../03b_dendRoAnalyst.Rmd) · [Stage figure (PNG)](figures/03b_dendroanalyst_phases.png)

## Process dendrometeR stem cycles

```mermaid
%%{init: {"theme":"base","themeVariables":{"primaryColor":"#E3F1E3","primaryTextColor":"#163F29","primaryBorderColor":"#547C60","lineColor":"#3C6549","edgeLabelBackground":"#FFFFFF","fontFamily":"Arial","fontSize":"18px"},"htmlLabels":false,"flowchart":{"htmlLabels":false,"useMaxWidth":false,"diagramPadding":12,"wrappingWidth":450,"nodeSpacing":18,"rankSpacing":21,"padding":10,"curve":"linear"}}}%%
flowchart TD
    accTitle: 03c · Run dendrometeR
    grid["Check the 02b grid in µm with is.dendro()"] --> gaps{"Gaps?"}
    gaps -->|No| phases["Run phase_def(), then cycle_stats()<br/>for increment sizes and end times"]
    gaps -->|Yes, filling on| fill["Fill gaps using numeric<br/>hours in version 1.1.1"]
    fill --> phases
    gaps -->|Yes, filling off| stop["Record the series as blocked"]
    phases -->|Success| save["Save results and per-series outcomes for 04"]:::out
    phases -->|Error| err["Record the failed step and error message<br/>for any native call that fails"]
    fill -.->|Error| err
    stop --> save
    err --> save
    classDef out fill:#D0E8D3,stroke:#375E44,stroke-width:2px,color:#143C25
```

The project corrects the units used by `fill_gaps()` in dendrometeR 1.1.1. Phase detection uses the installed package. Its two-peak error can also affect complete records. The optional precipitation view links each observation to its tower interval. [dendrometeR notebook](../03c_dendrometeR.Rmd) · [Stage figure (PNG)](figures/03c_dendrometer_phases.png)

## Compare the saved package results

```mermaid
%%{init: {"theme":"base","themeVariables":{"primaryColor":"#E3F1E3","primaryTextColor":"#163F29","primaryBorderColor":"#547C60","lineColor":"#3C6549","edgeLabelBackground":"#FFFFFF","fontFamily":"Arial","fontSize":"18px"},"htmlLabels":false,"flowchart":{"htmlLabels":false,"useMaxWidth":false,"diagramPadding":12,"wrappingWidth":450,"nodeSpacing":18,"rankSpacing":21,"padding":10,"curve":"linear"}}}%%
flowchart TD
    accTitle: 04 · Compare package outputs
    read["Read the three independent 03 batches<br/>Check the selected series, study dates and source data"] --> zg["Zero growth · treenetproc and dendRoAnalyst<br/>Match usable readings at the same timestamps"]
    read --> sc["Stem cycles · dendRoAnalyst and dendrometeR<br/>Use the overlap of the two records"]
    zg --> zstat["Compare increases in running maximum<br/>and paired tree water deficits in µm"]
    sc --> sstat["Count increments ending in the shared window<br/>Compare median sizes in µm"]
    zstat --> save["Save figures, tables, settings and outcomes<br/>Failed series retain their recorded status"]:::out
    sstat --> save
    classDef out fill:#D0E8D3,stroke:#375E44,stroke-width:2px,color:#143C25
```

A zero count means the method completed and detected no increments ending in the shared window. A blank paired count indicates unavailable results. [Comparison notebook](../04_compare_growth.Rmd) · [Stage figure (PNG)](figures/04_compare_growth.png)

## Choose settings for the optional merge

```mermaid
%%{init: {"theme":"base","themeVariables":{"primaryColor":"#E3F1E3","primaryTextColor":"#163F29","primaryBorderColor":"#547C60","lineColor":"#3C6549","edgeLabelBackground":"#FFFFFF","fontFamily":"Arial","fontSize":"18px"},"htmlLabels":false,"flowchart":{"htmlLabels":false,"useMaxWidth":false,"diagramPadding":12,"wrappingWidth":450,"nodeSpacing":18,"rankSpacing":21,"padding":10,"curve":"linear"}}}%%
flowchart TD
    accTitle: 05a · Set the optional FLUXNET merge
    input["Start with the reviewed treenetproc export<br/>Use the tower file, clock and anchor from 00a"] --> points["Choose boundary points every 30 or 60 minutes<br/>Default: every 30 minutes"]
    points --> fields["Choose FLUXNET columns and inclusive dates<br/>Defaults: all columns and the full available period"]
    fields --> save["Save the private 05a settings for 05b"]:::out
    classDef out fill:#D0E8D3,stroke:#375E44,stroke-width:2px,color:#143C25
```

The merge date range is independent of the package study period. Point selection preserves the full-resolution source export. [Merge settings starter](../templates/05a_edit_merge_settings.Rmd) · [Stage figure (PNG)](figures/05a_flux_merge_settings.png)

## Align reviewed points with FLUXNET intervals

```mermaid
%%{init: {"theme":"base","themeVariables":{"primaryColor":"#E3F1E3","primaryTextColor":"#163F29","primaryBorderColor":"#547C60","lineColor":"#3C6549","edgeLabelBackground":"#FFFFFF","fontFamily":"Arial","fontSize":"18px"},"htmlLabels":false,"flowchart":{"htmlLabels":false,"useMaxWidth":false,"diagramPadding":12,"wrappingWidth":450,"nodeSpacing":18,"rankSpacing":21,"padding":10,"curve":"linear"}}}%%
flowchart TD
    accTitle: 05b · Join reviewed points to FLUXNET
    tree["Read the dated 03a export and its metadata<br/>Select 30- or 60-minute points"]
    tower["Read half-hourly FLUXNET intervals<br/>Use the configured start or end time"] --> anchor["At noon, start selects 12:00–12:30<br/>and end selects 11:30–12:00"]
    anchor --> match{"Any shared time?"}
    tree --> match
    match -->|None in any series| stop["Stop and review the dates,<br/>time zone and interval anchor"]
    match -->|Yes| save["Join by site-local time and save coverage<br/>Keep both interval bounds and unmatched rows"]:::out
    classDef out fill:#D0E8D3,stroke:#375E44,stroke-width:2px,color:#143C25
```

The example uses site-local times. The default interval anchor is provisionally `start`. Selection preserves the measured dendrometer values and their full-resolution source. Tower half-hours remain in the combined output even at hourly dendrometer spacing. [05b_environmental_merge.png](figures/05b_environmental_merge.png) · [Alignment choices](../05b_merge_environmental_data.Rmd#inputs-and-alignment)
