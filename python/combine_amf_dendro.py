#!/usr/bin/env python3
"""Preserve FLUXNET half-hours and join dendrometer points at a selected boundary."""

from __future__ import annotations

import csv
import hashlib
import os
from dataclasses import dataclass
from datetime import datetime, timedelta, timezone
from pathlib import Path
from tempfile import TemporaryDirectory

AMF_START = "TIMESTAMP_START"
AMF_END = "TIMESTAMP_END"
SERIES_COLUMN = "tree_id"  # 03a_ stores the derived processing-series ID here.
TIMESTAMP_COLUMN = "ts"
NA_VALUE = "NA"
AMF_COLUMNS_FOR_FEWER_OUTPUT = [
    "VPD_F", "SWC_F_MDS_1", "GPP_DT_VUT_REF", "TA_F",
    "P_F", "SW_IN_F", "TS_F_MDS_1", "NEE_VUT_REF",
]
# Keep frost and sparse flags in the full outputs.
EXCLUDED_DENDRO_COLUMNS = {"frost", "flags"}


@dataclass(frozen=True)
class AlignmentSettings:
    site_id: str
    project_tz: str
    offset_minutes: int
    reso_minutes: int
    anchor: str
    fluxnet_columns: tuple[str, ...] | None = None
    period_start: datetime | None = None
    period_end: datetime | None = None
    merge_reso_minutes: int = 30

    def __post_init__(self) -> None:
        if not self.site_id.strip() or not self.project_tz.strip():
            raise ValueError("Site and project timezone must be configured in 00_.")
        if self.reso_minutes <= 0:
            raise ValueError("Dendrometer processing resolution must be positive.")
        if self.merge_reso_minutes not in {30, 60}:
            raise ValueError("Merge point spacing must be 30 or 60 minutes.")
        if self.anchor not in {"start", "end"}:
            raise ValueError("FLUXNET interval anchor must be 'start' or 'end'.")
        if not -1440 < self.offset_minutes < 1440:
            raise ValueError("Project UTC offset must be less than 24 hours.")
        if self.fluxnet_columns is not None and (
            not self.fluxnet_columns or any(not c.strip() for c in self.fluxnet_columns)
            or len(set(self.fluxnet_columns)) != len(self.fluxnet_columns)
        ):
            raise ValueError("FLUXNET columns must be unique, nonempty source column names.")
        if (self.period_start is None) != (self.period_end is None):
            raise ValueError("Configure both merge-period bounds or leave both unset.")
        if self.period_start is not None:
            if any(bound.utcoffset() != timedelta(minutes=self.offset_minutes)
                   for bound in (self.period_start, self.period_end)):
                raise ValueError("Merge-period bounds must carry the configured UTC offset.")
            if self.period_start >= self.period_end:
                raise ValueError("Merge period needs increasing start/end timestamps.")

    @property
    def zone(self) -> timezone:
        return timezone(timedelta(minutes=self.offset_minutes))

    @property
    def anchor_column(self) -> str:
        return AMF_START if self.anchor == "start" else AMF_END

    def in_period(self, timestamp: datetime) -> bool:
        return self.period_start is None or self.period_start <= timestamp <= self.period_end


def required_env(name: str) -> str:
    value = os.environ.get(name, "").strip()
    if not value:
        raise RuntimeError(f"{name} is required; run this script through 05b_.")
    return value


def find_project_root(start: Path) -> Path:
    for candidate in (start, *start.parents):
        if (candidate / "pd2env.Rproj").exists():
            return candidate
    raise FileNotFoundError(f"Could not find pd2env.Rproj above {start}")


def find_latest_dendro_csv(input_dir: Path) -> Path:
    prefix = "combined_dendro_data_"
    dated = []
    for path in sorted(input_dir.glob(f"{prefix}*.csv")):
        try:
            date = datetime.strptime(path.stem[len(prefix):], "%Y_%m_%d")
        except ValueError:
            continue
        dated.append((date, path))
    if not dated:
        raise FileNotFoundError(f"No {prefix}YYYY_MM_DD.csv files found in {input_dir}")
    return max(dated, key=lambda pair: pair[0])[1]


def check_header(header: list[str] | None, required: list[str], path: Path) -> list[str]:
    if not header or len(set(header)) != len(header) or any(not c for c in header):
        raise ValueError(f"{path} needs a nonempty CSV header with unique columns.")
    missing = set(required) - set(header)
    if missing:
        raise ValueError(f"{path} is missing columns: {sorted(missing)}")
    return header


def parse_timestamp(value: str, settings: AlignmentSettings) -> datetime:
    parsed = datetime.fromisoformat(value)
    if parsed.utcoffset() != timedelta(minutes=settings.offset_minutes):
        raise ValueError(f"Timestamp must carry configured offset {settings.zone}: {value}")
    if parsed.second or parsed.microsecond:
        raise ValueError(f"Timestamp must have zero seconds: {value}")
    return parsed


def check_grid(timestamp: datetime, minutes: int) -> None:
    if (timestamp.hour * 60 + timestamp.minute) % minutes:
        raise ValueError(f"Timestamp is off the {minutes}-minute grid: {timestamp}")


def amf_intervals(reader: csv.DictReader, zone: timezone):
    """Read FLUXNET half-hours in order on the site's fixed local clock."""
    previous = None
    for row in reader:
        start = datetime.strptime(row[AMF_START], "%Y%m%d%H%M").replace(tzinfo=zone)
        end = datetime.strptime(row[AMF_END], "%Y%m%d%H%M").replace(tzinfo=zone)
        check_grid(start, 30)
        check_grid(end, 30)
        if end - start != timedelta(minutes=30):
            raise ValueError(f"FLUXNET interval must span 30 minutes: {row[AMF_START]}")
        if previous is not None and start <= previous:
            raise ValueError(f"Duplicate or unsorted FLUXNET interval: {row[AMF_START]}")
        previous = start
        yield start, end, row


def seek_weather_window(src, first_key: bytes) -> None:
    """Skip older blocks of a timestamp-sorted FLUXNET CSV before parsing rows."""
    data_start = low = src.tell()
    high = src.seek(0, os.SEEK_END)
    while high - low > 65536:
        middle = (low + high) // 2
        src.seek(middle)
        src.readline()  # Finish the partial row before reading a timestamp.
        key = src.readline().partition(b",")[0].strip(b'"')
        if not key:
            high = middle
        elif len(key) != 12 or not key.isdigit():
            low = data_start
            break
        elif key < first_key:
            low = src.tell()
        else:
            high = middle
    src.seek(low)


def read_qc_weather(path: str, offset_minutes: int, first_point: float, last_point: float) -> dict:
    """Return the overlapping half-hours as columns for an R data frame."""
    zone = timezone(timedelta(minutes=offset_minutes))
    source = Path(path)
    with source.open("rb") as src:
        header = next(csv.reader([src.readline().decode("utf-8-sig")]))
        check_header(header, [AMF_START, AMF_END], source)
        fields = {}
        for name, candidates in (("precip", ("P_F", "P")), ("air_temp", ("TA_F", "TA")),
                                 ("vpd", ("VPD_F", "VPD")), ("relative_humidity", ("RH",))):
            field = next((candidate for candidate in candidates if candidate in header), None)
            fields[name] = field
            qc = field + "_QC" if field else None
            fields[name + "_qc"] = qc if qc in header else None
        if not any(fields.values()):
            raise ValueError("The file needs precipitation (P_F or P), air temperature (TA_F or TA), VPD (VPD_F or VPD), or relative humidity (RH).")

        columns = {name: [] for name in ("interval_start", "interval_end", *fields)}
        if first_point > last_point:
            return columns
        if header[0] == AMF_START:
            first = datetime.fromtimestamp(first_point, zone)
            first = first.replace(minute=first.minute // 30 * 30, second=0, microsecond=0)
            seek_weather_window(src, first.strftime("%Y%m%d%H%M").encode("ascii"))
        reader = csv.DictReader((line.decode("utf-8") for line in src), fieldnames=header)
        for start, end, row in amf_intervals(reader, zone):
            if start.timestamp() > last_point:
                break
            if end.timestamp() <= first_point:
                continue
            columns["interval_start"].append(start.timestamp())
            columns["interval_end"].append(end.timestamp())
            for name, field in fields.items():
                raw = row.get(field) if field else None
                value = float(raw) if raw and raw.strip() not in {"", "NA"} else float("nan")
                columns[name].append(float("nan") if value == -9999 else value)
            # Some products supply RH directly without a companion quality column.
            if fields["relative_humidity_qc"] and columns["relative_humidity_qc"][-1] != 0:
                columns["relative_humidity"][-1] = float("nan")
    return columns


def normalize_amf(source: Path, output: Path, settings: AlignmentSettings) -> int:
    count = 0
    with source.open(newline="", encoding="utf-8-sig") as src, output.open(
        "w", newline="", encoding="utf-8"
    ) as dst:
        reader = csv.DictReader(src)
        required = [AMF_START, AMF_END, *(settings.fluxnet_columns or ())]
        header = check_header(reader.fieldnames, required, source)
        if settings.fluxnet_columns is not None:
            header = list(dict.fromkeys(required))
        writer = csv.DictWriter(dst, fieldnames=header,
                                extrasaction="raise" if settings.fluxnet_columns is None else "ignore")
        writer.writeheader()
        for start, end, row in amf_intervals(reader, settings.zone):
            anchor = start if settings.anchor == "start" else end
            if not settings.in_period(anchor):
                continue
            row[AMF_START] = start.isoformat(timespec="seconds")
            row[AMF_END] = end.isoformat(timespec="seconds")
            writer.writerow(row)
            count += 1
    if not count:
        raise ValueError("FLUXNET input has no data rows in the selected merge period.")
    return count


def load_amf(path: Path, settings: AlignmentSettings):
    by_timestamp = {}
    with path.open(newline="", encoding="utf-8-sig") as src:
        reader = csv.DictReader(src)
        header = check_header(reader.fieldnames, [AMF_START, AMF_END], path)
        for row in reader:
            timestamp = parse_timestamp(row[settings.anchor_column], settings)
            if timestamp in by_timestamp:
                raise ValueError(f"Duplicate FLUXNET anchor timestamp: {timestamp}")
            by_timestamp[timestamp] = [row[column] for column in header]
    return header, by_timestamp


def load_dendro(path: Path, settings: AlignmentSettings):
    by_series = {}
    with path.open(newline="", encoding="utf-8-sig") as src:
        reader = csv.DictReader(src)
        header = check_header(reader.fieldnames, [SERIES_COLUMN, TIMESTAMP_COLUMN], path)
        data_columns = [c for c in header if c not in {SERIES_COLUMN, TIMESTAMP_COLUMN}]
        if not data_columns:
            raise ValueError("Dendrometer input has no measurement columns.")
        for row in reader:
            series = row[SERIES_COLUMN]
            if not series or any(c not in "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._-" for c in series):
                raise ValueError(f"Invalid processing-series ID: {series!r}")
            timestamp = parse_timestamp(row[TIMESTAMP_COLUMN], settings)
            check_grid(timestamp, settings.reso_minutes)
            if not settings.in_period(timestamp):
                continue
            # Select existing boundary points; keep every field unchanged.
            if (timestamp.hour * 60 + timestamp.minute) % settings.merge_reso_minutes:
                continue
            history = by_series.setdefault(series, {})
            if timestamp in history:
                raise ValueError(f"Duplicate dendrometer row for {series} at {timestamp}")
            history[timestamp] = [row[column] for column in data_columns]
    if not by_series:
        raise ValueError("Dendrometer input has no boundary points on the selected merge grid and period.")
    return data_columns, by_series


def check_dendro_metadata(path: Path, settings: AlignmentSettings) -> Path:
    metadata_path = path.with_name(path.stem + "_metadata.csv")
    if not metadata_path.is_file():
        raise ValueError(f"Missing {metadata_path.name}; re-run 03a_ onward with current settings.")
    with metadata_path.open(newline="", encoding="utf-8-sig") as src:
        records = list(csv.DictReader(src))
    expected = {
        "site_id": settings.site_id,
        "project_tz": settings.project_tz,
        "utc_offset_min": str(settings.offset_minutes),
        "reso_min": str(settings.reso_minutes),
    }
    if len(records) != 1 or any(records[0].get(k) != v for k, v in expected.items()):
        raise ValueError("Dendrometer export metadata differs from current settings; re-run 03a_ onward.")
    return metadata_path


def alignment_coverage(amf, dendro) -> list[dict]:
    rows = []
    amf_times = set(amf)
    for series, history in dendro.items():
        times = set(history)
        rows.append({
            "series_id": series,
            "dendro_grid_rows": len(times),
            "matched_grid_timestamps": len(times & amf_times),
            "dendro_only_timestamps": len(times - amf_times),
            "fluxnet_only_timestamps": len(amf_times - times),
        })
    if not any(row["matched_grid_timestamps"] for row in rows):
        raise ValueError("No overlapping dendrometer and FLUXNET timestamps; review timezone, dates, and anchor.")
    return rows


def write_combined(path: Path, amf_columns: list[str], amf, dendro_columns: list[str], dendro):
    prefixed = [f"{series}_{column}" for series in dendro for column in dendro_columns]
    header = [TIMESTAMP_COLUMN] + amf_columns + prefixed
    check_header(header, [], path)
    timestamps = sorted(set(amf).union(*(set(history) for history in dendro.values())))
    with path.open("w", newline="", encoding="utf-8") as dst:
        writer = csv.writer(dst)
        writer.writerow(header)
        for timestamp in timestamps:
            values = [timestamp.isoformat(timespec="seconds")]
            values.extend(amf.get(timestamp, [NA_VALUE] * len(amf_columns)))
            for history in dendro.values():
                values.extend(history.get(timestamp, [NA_VALUE] * len(dendro_columns)))
            writer.writerow(values)
    return header, prefixed, len(timestamps)


def write_split_outputs(output_dir: Path, data_columns: list[str], dendro) -> None:
    for series, history in dendro.items():
        path = output_dir / f"combined-dendro-{series}.csv"
        with path.open("w", newline="", encoding="utf-8") as dst:
            writer = csv.writer(dst)
            writer.writerow([SERIES_COLUMN, TIMESTAMP_COLUMN] + data_columns)
            for timestamp, values in history.items():
                writer.writerow([series, timestamp.isoformat(timespec="seconds")] + values)


def filter_dendro_rows(source: Path, output: Path, columns: list[str]) -> int:
    # Retain a timestamp when any series has data.
    count = 0
    with source.open(newline="", encoding="utf-8") as src, output.open(
        "w", newline="", encoding="utf-8"
    ) as dst:
        reader = csv.DictReader(src)
        writer = csv.DictWriter(dst, fieldnames=reader.fieldnames)
        writer.writeheader()
        for row in reader:
            if any(row[column] != NA_VALUE for column in columns):
                writer.writerow(row)
                count += 1
    return count


def write_subset(source: Path, output: Path, columns: list[str]) -> None:
    with source.open(newline="", encoding="utf-8") as src, output.open(
        "w", newline="", encoding="utf-8"
    ) as dst:
        reader = csv.DictReader(src)
        check_header(reader.fieldnames, columns, source)
        writer = csv.DictWriter(dst, fieldnames=columns, extrasaction="ignore")
        writer.writeheader()
        writer.writerows(reader)


def write_records(path: Path, rows: list[dict]) -> None:
    with path.open("w", newline="", encoding="utf-8") as dst:
        writer = csv.DictWriter(dst, fieldnames=list(rows[0]))
        writer.writeheader()
        writer.writerows(rows)


def write_metrics(path: Path, metrics: dict) -> None:
    write_records(path, [{"metric": key, "value": value} for key, value in metrics.items()])


def make_stats_output(source: Path, output: Path, settings: AlignmentSettings) -> None:
    with source.open(newline="", encoding="utf-8") as src:
        dates = {parse_timestamp(row[TIMESTAMP_COLUMN], settings).date() for row in csv.DictReader(src)}
    if not dates:
        raise ValueError("No dendrometer rows remain for date coverage statistics.")
    days = (max(dates) - min(dates)).days + 1
    write_metrics(output, {
        "source_file": source.name,
        "start_date": min(dates).isoformat(),
        "end_date": max(dates).isoformat(),
        "total_days_in_dataset": len(dates),
        "total_days_in_time_range": days,
        "days_missing_from_time_range": days - len(dates),
    })


def sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as src:
        for block in iter(lambda: src.read(1024 * 1024), b""):
            digest.update(block)
    return digest.hexdigest()


def run_merge(amf_source: Path, dendro_source: Path, output_dir: Path,
              settings: AlignmentSettings) -> dict:
    metadata_path = check_dendro_metadata(dendro_source, settings)
    data_columns, dendro = load_dendro(dendro_source, settings)
    output_dir.mkdir(parents=True, exist_ok=True)
    # Replace final outputs after the input and coverage checks.
    with TemporaryDirectory(prefix=".alignment-", dir=output_dir) as work:
        staging = Path(work)
        amf_rows = normalize_amf(amf_source, staging / "AMF-aligned.csv", settings)
        amf_columns, amf = load_amf(staging / "AMF-aligned.csv", settings)
        coverage = alignment_coverage(amf, dendro)
        subset_amf_columns = (AMF_COLUMNS_FOR_FEWER_OUTPUT if settings.fluxnet_columns is None
                              else list(settings.fluxnet_columns))
        subset = list(dict.fromkeys([TIMESTAMP_COLUMN, AMF_START, AMF_END] + subset_amf_columns))
        subset += [
            f"{series}_{column}" for series in dendro for column in data_columns
            if column not in EXCLUDED_DENDRO_COLUMNS
        ]
        final_header = [TIMESTAMP_COLUMN] + amf_columns + [
            f"{series}_{column}" for series in dendro for column in data_columns
        ]
        check_header(final_header, subset, staging / "AMF-combined.csv")
        write_split_outputs(staging, data_columns, dendro)
        _, prefixed, union_rows = write_combined(
            staging / "AMF-combined.csv", amf_columns, amf, data_columns, dendro
        )
        dendro_rows = filter_dendro_rows(
            staging / "AMF-combined.csv", staging / "AMF-combined-dendro-only.csv", prefixed
        )
        subset_path = staging / "AMF-combined-dendro-only-varsubset.csv"
        write_subset(staging / "AMF-combined-dendro-only.csv", subset_path, subset)
        make_stats_output(subset_path, staging / "AMF-combined-dendro-only-varsubset-stats.csv", settings)
        write_records(staging / "alignment_coverage.csv", coverage)
        amf_times = set(amf)
        dendro_times = set().union(*(set(history) for history in dendro.values()))
        metrics = {
            "run_utc": datetime.now(timezone.utc).isoformat(timespec="seconds"),
            "site_id": settings.site_id,
            "project_tz": settings.project_tz,
            "utc_offset_min": settings.offset_minutes,
            "reso_min": settings.reso_minutes,
            "merge_reso_min": settings.merge_reso_minutes,
            "dendro_point_selection": "existing_boundary_points_no_averaging",
            "fluxnet_interval_minutes": 30,
            "fluxnet_anchor": settings.anchor,
            "join_column": settings.anchor_column,
            "fluxnet_columns_requested": ("all" if settings.fluxnet_columns is None
                                           else ";".join(settings.fluxnet_columns)),
            "fluxnet_columns_retained": ";".join(amf_columns),
            "merge_start": settings.period_start.isoformat() if settings.period_start is not None else "",
            "merge_end": settings.period_end.isoformat() if settings.period_end is not None else "",
            "amf_source": str(amf_source.resolve()),
            "amf_sha256": sha256(amf_source),
            "dendro_source": str(dendro_source.resolve()),
            "dendro_sha256": sha256(dendro_source),
            "dendro_metadata_sha256": sha256(metadata_path),
            "fluxnet_rows": amf_rows,
            "matched_grid_timestamps": len(amf_times & dendro_times),
            "fluxnet_only_timestamps": len(amf_times - dendro_times),
            "dendro_only_timestamps": len(dendro_times - amf_times),
            "union_rows": union_rows,
            "dendro_present_rows": dendro_rows,
        }
        write_metrics(staging / "merge_run_metadata.csv", metrics)
        staged_files = list(staging.iterdir())
        inputs = {p.resolve() for p in (amf_source, dendro_source, metadata_path)}
        if any((output_dir / p.name).resolve() in inputs for p in staged_files):
            raise ValueError("Output path would overwrite an input file; choose a separate output directory.")
        for path in staged_files:
            path.replace(output_dir / path.name)
    print(f"Merged {amf_rows} FLUXNET half-hours on {settings.anchor_column}; "
          f"{metrics['matched_grid_timestamps']} shared grid timestamps, {union_rows} union rows.")
    print(f"Outputs: {output_dir}")
    return metrics


def main() -> None:
    start = Path(__file__).resolve().parent if "__file__" in globals() else Path.cwd().resolve()
    root = find_project_root(start)
    columns = os.environ.get("PD2ENV_FLUXNET_COLUMNS", "").strip()
    period_start = os.environ.get("PD2ENV_MERGE_START", "").strip()
    period_end = os.environ.get("PD2ENV_MERGE_END", "").strip()
    settings = AlignmentSettings(
        site_id=required_env("PD2ENV_SITE_ID"),
        project_tz=required_env("PD2ENV_PROJECT_TZ"),
        offset_minutes=int(required_env("PD2ENV_UTC_OFFSET_MINUTES")),
        reso_minutes=int(required_env("PD2ENV_RESO_MINUTES")),
        merge_reso_minutes=int(os.environ.get("PD2ENV_MERGE_RESO_MINUTES", "30")),
        anchor=required_env("PD2ENV_FLUXNET_ANCHOR"),
        fluxnet_columns=tuple(columns.split(";")) if columns else None,
        period_start=datetime.fromisoformat(period_start) if period_start else None,
        period_end=datetime.fromisoformat(period_end) if period_end else None,
    )
    run_merge(
        root / required_env("PD2ENV_FLUXNET_FILE"),
        find_latest_dendro_csv(root / os.environ.get("PD2ENV_DENDRO_INPUT_DIR", "03d_dendro_output")),
        root / required_env("PD2ENV_PYTHON_OUTPUT_DIR"),
        settings,
    )


if __name__ == "__main__":
    main()
