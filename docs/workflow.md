# Workflow diagram

The overview below shows the earlier comparison inputs. Solid arrows show implemented routes and dashed arrows show planned work. For the current run, finish the three independent package routes, then compare their saved outputs in `04_`. The `05_` environmental merge is optional. [Current run order](../README.md#choose-what-to-run-next) · [Settings starter](../templates/00a_edit_settings.Rmd) · [Load and check settings](../00b_load_and_check_settings.Rmd)

```mermaid
flowchart TD
    DEPLOY["Site deployment CSV<br/>Organ codes: trunk t, branch b, lower branch bl, upper branch bu"] --> SETUP["00b: load settings and validate deployments"]
    OPEN["Open pd2env.Rproj<br/>Startup creates missing private settings"] --> LOCAL["00a: edit site and run settings<br/>Project-root notebook ignored by Git"]
    STARTER["Public templates/00a_edit_settings.Rmd<br/>Defaults and setting explanations"] -->|copied on first open| LOCAL
    STARTER -->|defaults for newly added settings| SETUP
    LOCAL --> SETUP
    SETUP --> SCREEN["01a: list inputs and empty exports<br/>Match each nonempty CSV to downloaded readings"]
    RAW["Raw TOMST downloads and supporting files<br/>under raw_dendro_dir"] --> SCREEN
    SCREEN --> CONTENT["01a: skip exact and padding-only copies<br/>Explain same-date ordered containment"]
    CONTENT --> HISTORY["Unconfirmed file: find a confirmed same-sensor export on another date<br/>Check ordered containment in both directions"]
    HISTORY --> REVIEW["Review conflicting identity, file choices and proposed SN corrections in R<br/>Keep full matches separate from partial history agreement"]
    REVIEW --> RESOLVE["Copy selections under their reviewed sensor labels<br/>Keep unconfirmed labels explicit; preserve originals<br/>Write reports and complete the manifest when decisions are settled"]
    RESOLVE --> SHARED["01b–01c: merge manifest-listed histories<br/>Assign deployments, review QA/QC, preclean"]
    SHARED --> CHECK["Shared checkpoint<br/>Flag 0 by default, zero measurements retained<br/>Observed timestamps, dendrometer µm and T1 °C"]
    CHECK --> SELECT{"02: select series and dates before widening/gridding<br/>package_outputs"}

    SELECT -->|treenetproc| T["µm and T1 °C<br/>Per-series tables; character timestamps"]
    SELECT -->|dendRoAnalyst| A["mm; wide table<br/>POSIXct Time; observed timestamps"]
    SELECT -->|dendrometeR| D["µm; regular raw-cadence grid<br/>Missing measurements NA; no interpolation<br/>Incompatible series reported in format_status.csv"]

    T --> TP["03a: treenetproc<br/>Sections: L1, L2, reviewed corrections, export<br/>reso defaults to instrument cadence; keep full-resolution outputs"]
    CORR["Private correction CSV"] --> TP
    TP -->|combined CSV and metadata in agg_dir| MERGE["05: select existing dendrometer boundary points<br/>merge_reso 30/60 min; no averaging<br/>Select FLUXNET columns and merge dates"]
    AMF["AmeriFlux FLUXNET<br/>Intended source for all three tracks"] --> MERGE
    MERGE --> END["Time-aligned dendrometer<br/>and environmental dataset"]

    A --> AP["03b: dendRoAnalyst 2.0.0<br/>Native zero-growth processing"]
    D --> DP["03c: dendrometeR<br/>Native phases and cycle statistics"]
    AMF -.-> PREP["Planned shared environmental preparation<br/>Package-native input formats"]
    PREP -.-> AP
    PREP -.-> DP
    T --> COMP["04_compare_growth<br/>Zero-growth: treenetproc / dendRoAnalyst phase.zg<br/>Stem-cycle: dendrometeR / dendRoAnalyst phase.sc"]
    A --> COMP
    D --> COMP
    COMP --> PLOT["Two comparisons saved separately<br/>All selected series; native quantities in separate rows<br/>Workflow blocks, native errors, no-output outcomes and warnings retained"]
    AP -.-> FUTURE["Planned environmental integration<br/>Architecture undecided"]
    DP -.-> FUTURE
    TP -->|optional, manual| DEMO["Appended native capability demonstrations<br/>Separate objects; skipped during knitting<br/>No outputs feed the processing or merge routes"]
    AP -->|optional, manual| DEMO
    DP -->|optional, manual| DEMO
    EXAMPLES["Bundled paired climate examples<br/>Used only where site adapters are not prepared"] --> DEMO
```

The final comparisons use reviewed treenetproc growth, both saved dendRoAnalyst methods and saved dendrometeR stem-cycle outcomes. The reviewed treenetproc export also supplies the separate FLUXNET merge. [Native outputs](growth_comparison.md)

Each package notebook keeps its current route first and appends optional demonstrations of native capabilities. Saved project results are preferred. Bundled climate examples are separate from site observations and do not implement the planned AmeriFlux routes. Their syntax and API use have been reviewed; execution and scientific validation remain pending.

[Run order](../README.md) · [Deployments and reconciliation](deployment_metadata.md) · [Checkpoint and formats](precleaned_data.md) · [Native outputs](growth_comparison.md)

## Reconcile readings and assign deployments

```mermaid
%%{init: {"theme":"base","themeVariables":{"fontFamily":"Arial, sans-serif","fontSize":"16px","primaryColor":"#DDF2DE","primaryTextColor":"#174A2C","primaryBorderColor":"#578263","textColor":"#174A2C","lineColor":"#456E50","edgeLabelBackground":"#FFFFFF"},"flowchart":{"htmlLabels":true,"diagramPadding":12,"nodeSpacing":22,"rankSpacing":30,"padding":13,"curve":"linear","wrappingWidth":440}}}%%
flowchart TD
    input["Read selected 01a downloads with their error flags.<br/>Check time zone labels separately for QC."]
    input --> within{"Within one file, does<br/>the timestamp repeat?"}
    within -->|No| single["Keep the single row with its flag."]
    within -->|Yes| duplicates["Use flag-0 rows if present, otherwise use all repeats.<br/>For each field, take the most frequent value.<br/>Break ties by first occurrence."]
    single --> valid
    duplicates --> valid["Drop rows dated after their download in UTC."]
    valid --> count["Across downloads, count support for each version<br/>at the same point dendrometer and timestamp."]
    count --> highest{"Is there a tie for<br/>the highest count?"}
    highest -->|No| best["Keep the sole or best-supported version."]
    highest -->|Yes| earliest["Use the earliest download supporting a tied version.<br/>Mark the choice for review."]
    best --> assign
    earliest --> assign["Assign by sensor and site-local deployment date."]
    assign -->|Outside usable dates| omit["Log the exclusion."]
    assign -->|Unique series and time| handoff["Write the series with its flags.<br/>01c applies the selected flag filter."]
    assign -->|Series and time collide| stopRun["Stop and review the<br/>deployment boundaries."]
```

## Decide what enters the QC checkpoint

```mermaid
%%{init: {"theme":"base","themeVariables":{"fontFamily":"Arial, sans-serif","fontSize":"16px","primaryColor":"#DDF2DE","primaryTextColor":"#174A2C","primaryBorderColor":"#578263","textColor":"#174A2C","lineColor":"#456E50","edgeLabelBackground":"#FFFFFF"},"flowchart":{"htmlLabels":true,"diagramPadding":12,"nodeSpacing":22,"rankSpacing":30,"padding":13,"curve":"linear","wrappingWidth":440}}}%%
flowchart TD
    review["Review signals, flags, missing values, gaps and structural checks.<br/>Choose the error flags to retain for this run."]
    review --> series{"Exclude the whole<br/>series on QC grounds?"}
    series -->|Yes| exclude["Record the series ID and reason.<br/>List it in the excluded manifest."]
    series -->|No| keep["Retain the series and check each row."]
    keep --> flag{"Keep this<br/>error flag?"}
    flag -->|No| dropFlag["Omit the row.<br/>Count a flag exclusion."]
    flag -->|Yes| measured{"Dendrometer value<br/>or T1 present?"}
    measured -->|No| dropEmpty["Omit the row.<br/>Count both measurements missing."]
    measured -->|Yes| save["Save the row at the observed time.<br/>A recorded zero counts."]
    save --> checkpoint["Review the site-wide checkpoint and series status.<br/>Choose study streams and dates in 02."]
```

## Format three independent package inputs

```mermaid
%%{init: {"theme":"base","themeVariables":{"fontFamily":"Arial, sans-serif","fontSize":"16px","primaryColor":"#DDF2DE","primaryTextColor":"#174A2C","primaryBorderColor":"#578263","textColor":"#174A2C","lineColor":"#456E50","edgeLabelBackground":"#FFFFFF"},"flowchart":{"htmlLabels":true,"diagramPadding":12,"nodeSpacing":22,"rankSpacing":30,"padding":13,"curve":"linear","wrappingWidth":440}}}%%
flowchart TD
    checkpoint["Read the reviewed 01c checkpoint."]
    checkpoint --> selectStreams["Select tree–organ series, dates and packages in 00a.<br/>Apply the series and date filters before formatting."]
    selectStreams --> tree["treenetproc<br/>One table per series<br/>Observed times<br/>Dendrometer in µm and T1 in °C"]
    selectStreams --> analyst["dendRoAnalyst<br/>One column per series<br/>All observed times across series<br/>Dendrometer in mm"]
    selectStreams --> meter["dendrometeR<br/>One column per on-grid series<br/>Instrument cadence, missing slots NA<br/>Dendrometer in µm"]
    tree --> a["03a · Alignment and cleaning"]
    analyst --> b["03b · Zero-growth processing"]
    meter --> c["03c · Phases and cycle statistics"]
```

## Review treenetproc corrections

```mermaid
%%{init: {"theme":"base","themeVariables":{"fontFamily":"Arial, sans-serif","fontSize":"16px","primaryColor":"#DDF2DE","primaryTextColor":"#174A2C","primaryBorderColor":"#578263","textColor":"#174A2C","lineColor":"#456E50","edgeLabelBackground":"#FFFFFF"},"flowchart":{"htmlLabels":true,"diagramPadding":12,"nodeSpacing":22,"rankSpacing":30,"padding":13,"curve":"linear","wrappingWidth":440}}}%%
flowchart TD
    screen["Compare aligned L1 and automatic L2, flagged changes<br/>and tree water deficit. Zoom to a year or month as needed."]
    screen --> finding{"What does the<br/>evidence support?"}
    finding -->|Plausible or uncertain signal| keep["Note the decision.<br/>Carry automatic L2 forward."]
    finding -->|Invalid interval or lasting offset| edit["Add or revise the registry entry.<br/>Use delete for an interval or force for an offset."]
    finding -->|Undo an automatic correction| reverse["Document a separate native reverse call<br/>using the current correction ID."]
    edit --> apply["Apply the registry to the original L2.<br/>Check the status and native plots."]
    apply --> accepted{"Accept the<br/>correction?"}
    accepted -->|No| edit
    accepted -->|Yes| export["Export the reviewed series at processing resolution."]
    keep --> export
```
