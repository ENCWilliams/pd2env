# Workflow diagrams

The main workflow runs from raw TOMST point dendrometer downloads through the package comparisons in `04_`. An export-only run can finish at `02b_`. The dashed branch in the appendix figures shows the optional `05b_` environmental merge. These diagrams describe the implemented code. Full integration and scientific validation remain open. [Run order](../README.md#choose-what-to-run-next) · [Generated files](output_folders.md)

The linked PNGs were exported before the latest workflow edits. The Mermaid diagrams below show the current workflow. When the figures are regenerated for the report, insert them at their original size and keep their proportions. Each is 300 dpi and fits within 6.5 × 8.4 inches on a portrait US Letter page. With one-inch margins, this leaves at least 0.6 inch for a caption.

## Appendix A — Workflow overview

```mermaid
%%{init: {"theme":"base","themeVariables":{"primaryColor":"#E3F1E3","primaryTextColor":"#163F29","primaryBorderColor":"#547C60","lineColor":"#3C6549","edgeLabelBackground":"#FFFFFF","fontFamily":"Arial","fontSize":"18px"},"htmlLabels":false,"flowchart":{"htmlLabels":false,"useMaxWidth":false,"diagramPadding":8,"wrappingWidth":220,"nodeSpacing":20,"rankSpacing":48,"padding":12,"curve":"linear"}}}%%
flowchart TD
    accTitle: Appendix A. From TOMST downloads to package comparisons
    raw["Raw TOMST downloads<br/>and site deployment records"] --> setup["00a_ Configure the site<br/>00b_ Validate settings and deployments"]
    setup --> verify["01a_ Verify and select downloads"]
    verify --> prep["01b_ Reconcile readings and assign deployments<br/>01c_ Review and save all site series"]
    prep --> fmt["02a_ Save the study choices<br/>02b_ Export inputs for each package<br/>02c_ Save package settings"]
    fmt --> tree["03a_ treenetproc<br/>Reviewed growth"]
    fmt --> analyst["03b_ dendRoAnalyst<br/>Zero growth and stem cycles"]
    fmt --> meter["03c_ dendrometeR<br/>Stem cycles"]
    tree -.-> merge["05a_ Save merge settings<br/>05b_ Join reviewed points and FLUXNET"]
    tree --> compare["04_ Compare zero growth and stem-cycle increments<br/>Save results by study period"]
    analyst --> compare
    meter --> compare
    class compare,merge output
    classDef output fill:#D0E8D3,stroke:#375E44,stroke-width:1.5px,color:#143C25
```

[Download the overview figure (PNG)](appendix_a_workflow.png)

## Appendix B — Detailed workflow

```mermaid
%%{init: {"theme":"base","themeVariables":{"primaryColor":"#E3F1E3","primaryTextColor":"#163F29","primaryBorderColor":"#547C60","lineColor":"#3C6549","edgeLabelBackground":"#FFFFFF","fontFamily":"Arial","fontSize":"18px"},"htmlLabels":false,"flowchart":{"htmlLabels":false,"useMaxWidth":false,"diagramPadding":8,"wrappingWidth":215,"nodeSpacing":18,"rankSpacing":18,"padding":12,"curve":"linear"}}}%%
flowchart TD
    accTitle: Appendix B. Data and decisions at each stage
    settings["00a_ Set site options<br/>00b_ Check settings and deployment overlaps by sensor and by tree/organ"] --> verify["01a_ Verify downloads<br/>Resolve file choices and save the manifest"]
    verify --> reconcile["01b_ Reconcile readings in UTC<br/>Drop unresolved measurement ties and report loss by deployment"]
    reconcile --> qc["01c_ Review site-wide signals, flags, gaps and optional weather<br/>Save all reviewed point dendrometer series"]
    qc --> reviewed["02a_ Choose series and package formats<br/>Use all dates or set a study period"]
    reviewed --> choose["02b_ Apply the series and dates and export the selected formats<br/>Review coverage and export status"]
    choose --> tinput["treenetproc input<br/>One long table at observed times<br/>Displacement in µm and T1 in °C"]
    choose --> ainput["dendRoAnalyst input<br/>Wide table at observed times, mm"]
    choose --> dinput["dendrometeR input<br/>Wide instrument grid, µm"]
    tinput --> tproc["03a_ Align on the 02c_ processing grid<br/>Clean and save reviewed L2"]
    ainput --> aproc["03b_ Apply 02c_ settings<br/>Spline gap filling on by default, smoothing off<br/>Run zero-growth and stem-cycle methods<br/>Optional drought indices and weather"]
    dinput --> dproc["03c_ Apply 02c_ gap and phase settings<br/>Detect stem cycles and calculate magnitudes<br/>Optional precipitation by observation"]
    tproc -.-> env["05a_ Choose spacing, columns and dates<br/>05b_ Join reviewed points to FLUXNET intervals"]
    tproc --> zg["04_ Zero growth<br/>Overlay growth since the first paired reading and mark differences<br/>Compare period growth and tree water deficit"]
    aproc --> zg
    aproc --> sc["04_ Plot native phases and stem-cycle increments<br/>Overlay event counts and magnitudes<br/>Mark times with different increment labels"]
    dproc --> sc
    zg --> copies["04_ Save results, settings and decisions for the explicit common study period"]
    sc --> copies
    class env,zg,sc,copies output
    classDef output fill:#D0E8D3,stroke:#375E44,stroke-width:1.5px,color:#143C25
    classDef decision fill:#F4F7EA,stroke:#597449,stroke-width:1.5px,color:#253E26
```

[Download the detailed figure (PNG)](appendix_b_workflow.png)

All three packages start with the same reviewed readings from `01c_`. For a comparison, choose a common continuous period after site-wide QC. Where coverage supports it, two growing seasons and the intervening winter allow review across January 1. Stage `04_` checks that the three saved batches agree and preserves each method’s units, timestamps and processing outcomes, including empty or failed series. The stem-cycle figure shows the end time of each increment over the study period. [Comparison quantities and outputs](growth_comparison.md)

The same half-hourly FLUXNET file can supply supporting weather views. In `01c_`, precipitation provides context for raw signals, and optional daily means and a half-hour scatterplot compare tower air with sensor T1 before processing. In `03b_`, tower air temperature, vapor pressure deficit, relative humidity and precipitation can be summarized for saved phases. In `03c_`, each observation can be linked to its original precipitation interval. The optional native demonstrations at the end of the package notebooks use separate objects and run manually. Their execution and final site validation remain pending.

## Verify download identity and select exports

The [01a_ decision diagram and file-selection rules](deployment_metadata.md#download-identity-and-file-selection-01a) cover sensor identity, competing exports and the completed manifest. [01a_download_identity.png](01a_download_identity.png) · [01a_download_identity.svg](01a_download_identity.svg)

## Reconcile readings and assign deployments

```mermaid
%%{init: {"theme":"base","themeVariables":{"primaryColor":"#E3F1E3","primaryTextColor":"#163F29","primaryBorderColor":"#547C60","lineColor":"#3C6549","edgeLabelBackground":"#FFFFFF","fontFamily":"Arial","fontSize":"18px"},"htmlLabels":false,"flowchart":{"htmlLabels":false,"useMaxWidth":false,"diagramPadding":8,"wrappingWidth":365,"nodeSpacing":18,"rankSpacing":16,"padding":12,"curve":"linear"}}}%%
flowchart TD
    accTitle: How 01b reconciles readings and assigns deployments
    files["01b_ Set aside fully repeated earlier downloads for each sensor"] --> order["Preserve original rows and indices<br/>Check clock and index jumps in file order"]
    order --> grid["From local project midnight, remove rows with nonzero seconds<br/>or minutes off the configured site-local grid"]
    grid --> flags["Keep the error flags selected in 00a_<br/>Show counts after each step and the duplicate timestamps remaining per file"]
    flags --> cutoff["Drop readings before the sensor’s first usable local date<br/>Then drop readings after the file’s UTC download date"]
    cutoff --> within["Prefer flag 0 and collapse rows matching on every field except index"]
    within --> start["Use the latest download with eligible readings for each sensor"]
    start --> gaps["Consult older files only at missing UTC timestamps"]
    gaps --> compare["Compare whole readings within the starting file or at a recovered time<br/>Prefer flag 0 when present"]
    compare --> zone["For otherwise matching readings, prefer the configured time zone code<br/>Otherwise use the earliest supporting source"]
    zone --> tie{"Multiple eligible readings remain?"}
    tie -->|Yes| code{"Exactly one version with the expected sensor code?"}
    code -->|Yes| assign
    code -->|No| mismatch{"Temperature or displacement differs?"}
    mismatch -->|Yes| drop["Drop the timestamp and save the candidates<br/>Report local ranges, loss percentages and stream gaps"]
    mismatch -->|No| review["Stop for review of conflicting metadata"]
    tie -->|No| assign["Assign by sensor and site-local deployment dates"]
    assign -->|Outside usable dates| exclusions["Log the exclusion"]
    assign -->|Overlap or collision| stoprun["Stop for deployment review"]
    assign -->|Unique assignment| save["Save the tree and organ series<br/>Carry flags into 01c_"]
    class tie,code,mismatch decision
    class save output
    classDef output fill:#D0E8D3,stroke:#375E44,stroke-width:1.5px,color:#143C25
    classDef decision fill:#F4F7EA,stroke:#597449,stroke-width:1.5px,color:#253E26
```

The final optional section of `01b_` compares duplicates and gaps in each download before and after applying the `00a_` flag selection. A timestamp drops out if none of its readings has a selected flag. [01b_reconcile_downloads.png](01b_reconcile_downloads.png) · [Reconciliation rules](deployment_metadata.md#exact-reconciliation-rules)

<a id="decide-what-enters-the-qc-checkpoint"></a>

## Which readings does 01c save?

```mermaid
%%{init: {"theme":"base","themeVariables":{"primaryColor":"#E3F1E3","primaryTextColor":"#163F29","primaryBorderColor":"#547C60","lineColor":"#3C6549","edgeLabelBackground":"#FFFFFF","fontFamily":"Arial","fontSize":"18px"},"htmlLabels":false,"flowchart":{"htmlLabels":false,"useMaxWidth":false,"diagramPadding":8,"wrappingWidth":220,"nodeSpacing":18,"rankSpacing":16,"padding":12,"curve":"linear"}}}%%
flowchart TD
    accTitle: Site-wide review and saved readings
    raw["01c_ Review point dendrometer metadata<br/>One row per stream with the percentage unexpected in each field"]
    raw --> signal["Review sensor ranges, TOMST span limits, annual coverage and gap counts<br/>Inspect one full-record raw trace per tree and organ"]
    precipitation["Optional tower precipitation<br/>Read the full observed span plus one day at each end"] -.-> context["Show the precipitation strip between the displacement and sensor T1 traces on the same date axis"]
    context -.-> signal
    signal --> has{"Displacement or T1 present?"}
    has -->|No| missing["Count and omit the row with both values missing"]
    has -->|Yes| keep["Keep its observed time and values<br/>Zero is valid"]
    keep --> saved["Save reviewed readings and status for all site series"]
    saved --> study["02a_ Choose series and package formats<br/>Keep the full record or enter dates"]
    class has decision
    class saved output
    classDef output fill:#D0E8D3,stroke:#375E44,stroke-width:1.5px,color:#143C25
    classDef decision fill:#F4F7EA,stroke:#597449,stroke-width:1.5px,color:#253E26
```

By default, the saved readings have error flag 0. The full-record overview shows raw displacement and sensor T1 on separate scales for one tree/organ per PDF page, with the tower precipitation strip between the traces. Save the study series and package period after this site-wide review. [01c_precleaning_decisions.png](01c_precleaning_decisions.png) · [Precleaned data files](precleaned_data.md)

## Format three independent package inputs

```mermaid
%%{init: {"theme":"base","themeVariables":{"primaryColor":"#E3F1E3","primaryTextColor":"#163F29","primaryBorderColor":"#547C60","lineColor":"#3C6549","edgeLabelBackground":"#FFFFFF","fontFamily":"Arial","fontSize":"18px"},"htmlLabels":false,"flowchart":{"htmlLabels":false,"useMaxWidth":false,"diagramPadding":8,"wrappingWidth":180,"nodeSpacing":20,"rankSpacing":48,"padding":12,"curve":"linear"}}}%%
flowchart TD
    accTitle: How 02b formats independent package inputs
    qc["02b_ Read the reviewed 01c_ data<br/>and source manifests"] --> select["Apply selected series and any date limits<br/>from private 02a_edit_data_selection.Rmd"]
    select --> packages["Prepare each selected package format independently"]
    packages --> tree["treenetproc<br/>Long table with observed local times as text<br/>Displacement in µm and T1 in °C"]
    packages --> analyst["dendRoAnalyst<br/>Wide table with R date-times in the RDS<br/>Displacement in mm"]
    packages --> meter["dendrometeR<br/>Local grid times as row names in the RDS<br/>Displacement in µm, missing readings as NA"]
    tree --> review["Review usable spans and blocked series<br/>Read export_coverage.csv and format_status.csv"]
    analyst --> review
    meter --> review
    review --> handoff["Finish with the exported inputs, or run<br/>the independent 03_ routes on the selected batch"]
    class handoff output
    classDef output fill:#D0E8D3,stroke:#375E44,stroke-width:1.5px,color:#143C25
```

The dendrometeR export reports grid incompatibilities by series. For the final comparison, run all three packages on the same selection. [02b_package_input_split.png](02b_package_input_split.png) · [Package-input formats](precleaned_data.md#package-formatting)

## Review treenetproc corrections

```mermaid
%%{init: {"theme":"base","themeVariables":{"primaryColor":"#E3F1E3","primaryTextColor":"#163F29","primaryBorderColor":"#547C60","lineColor":"#3C6549","edgeLabelBackground":"#FFFFFF","fontFamily":"Arial","fontSize":"18px"},"htmlLabels":false,"flowchart":{"htmlLabels":false,"useMaxWidth":false,"diagramPadding":8,"wrappingWidth":300,"nodeSpacing":55,"rankSpacing":20,"padding":12,"curve":"linear"}}}%%
flowchart TD
    accTitle: How 03a reviews treenetproc outputs before comparison and export
    align["03a_ Align displacement and T1 to L1 at the configured cadence<br/>Run L2 cleaning with native short-gap filling by default and retain its flags"] --> screen["Compare L1, L2 and flags<br/>Inspect a year, month or native diagnostic as needed"]
    screen --> needs{"Does the series need<br/>a registry correction?"}
    needs -->|Yes| draft["Enter delete or force with dates and reason<br/>Save and reload the private registry"]
    needs -->|No| keep["Accept automatic L2 for this series"]
    draft --> apply["Apply saved decisions to the original L2<br/>Review correction status and series history"]
    keep --> apply
    apply -->|Revise| draft
    apply --> batch["Save batch outcomes and successful reviewed files"]
    batch --> compare["04_ Comparison<br/>Read reviewed annual growth, running maximum and tree water deficit"]
    batch --> export["03a_ Full-resolution export<br/>Combine the verified series for 05b_"]
    batch --> summaries["Optional section of 03a_<br/>Annual season estimates and summary figures"]
    class needs decision
    class compare,export,summaries output
    classDef output fill:#D0E8D3,stroke:#375E44,stroke-width:1.5px,color:#143C25
    classDef decision fill:#F4F7EA,stroke:#597449,stroke-width:1.5px,color:#253E26
```

A native `reverse` action requires separate review using the current correction ID. The registry accepts `delete` and `force`. The reviewed-history figure shows cleaned displacement, the running maximum, annual growth and tree water deficit across years. [03a_treenetproc_review.png](03a_treenetproc_review.png) · [Correction decisions](../03a_treenetproc.Rmd#manual-corrections)

## Align reviewed points with FLUXNET intervals

```mermaid
%%{init: {"theme":"base","themeVariables":{"primaryColor":"#E3F1E3","primaryTextColor":"#163F29","primaryBorderColor":"#547C60","lineColor":"#3C6549","edgeLabelBackground":"#FFFFFF","fontFamily":"Arial","fontSize":"18px"},"htmlLabels":false,"flowchart":{"htmlLabels":false,"useMaxWidth":false,"diagramPadding":8,"wrappingWidth":215,"nodeSpacing":55,"rankSpacing":20,"padding":12,"curve":"linear"}}}%%
flowchart TD
    accTitle: How 05b joins a reviewed noon point to a tower interval
    point["05b_ Read the reviewed 03a_ export and metadata<br/>Select existing points at :00 and :30 for 30 min, or :00 for 60 min"]
    tower["Read the FLUXNET half-hours<br/>Keep both interval boundaries"] --> anchor{"Which boundary is the join key?"}
    anchor -->|Start| start["12:00 begins the interval<br/>12:00–12:30"]
    anchor -->|End| finish["12:00 ends the interval<br/>11:30–12:00"]
    start --> match["Use the selected interval for 12:00"]
    finish --> match
    point --> join["Join the noon point on the configured clock<br/>Use the inclusive merge period"]
    match --> join
    join --> outputfile["Save the joined table and coverage reports<br/>Unmatched rows retain missing values"]
    class anchor decision
    class outputfile output
    classDef output fill:#D0E8D3,stroke:#375E44,stroke-width:1.5px,color:#143C25
    classDef decision fill:#F4F7EA,stroke:#597449,stroke-width:1.5px,color:#253E26
```

The example uses site-local times. The default interval anchor is provisionally `start`. Selection preserves the measured dendrometer values and their full-resolution source. Tower half-hours remain in the combined output even at hourly dendrometer spacing. [05b_environmental_merge.png](05b_environmental_merge.png) · [Alignment choices](../05b_merge_environmental_data.Rmd#inputs-and-alignment)
