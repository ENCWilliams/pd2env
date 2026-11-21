# Workflow diagram

Solid arrows show implemented routes. Dashed arrows show planned work. [Settings starter](../templates/00a_edit_settings.Rmd) · [Load and check settings](../00b_load_and_check_settings.Rmd)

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

The zero-growth comparison uses automatic treenetproc L1/L2. The standalone dendRoAnalyst run keeps zero-growth as its default. The reviewed treenetproc route supplies the export for the FLUXNET merge, where this workflow ends.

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
