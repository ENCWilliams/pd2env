"""Synthetic merge checks; all generated files live in temporary directories."""
import csv
import sys
import tempfile
import unittest
from dataclasses import replace
from datetime import datetime, timedelta
from pathlib import Path
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "python"))
import combine_amf_dendro as merge


def write_csv(path, header, rows):
    with path.open("w", newline="", encoding="utf-8") as dst:
        writer = csv.writer(dst)
        writer.writerow(header)
        writer.writerows(rows)


def read_csv(path):
    with path.open(newline="", encoding="utf-8") as src:
        return list(csv.DictReader(src))


class TimeAlignmentTests(unittest.TestCase):
    def setUp(self):
        self.workspace = tempfile.TemporaryDirectory()
        self.addCleanup(self.workspace.cleanup)
        self.root = Path(self.workspace.name)
        self.amf = self.root / "fluxnet.csv"
        self.dendro = self.root / "combined_dendro_data_2025_06_02.csv"
        self.output = self.root / "outputs"
        self.settings = merge.AlignmentSettings("site_demo", "Etc/GMT+8", -480, 30, "start")
        self.start = datetime(2025, 6, 1, 23, tzinfo=self.settings.zone)
        self.amf_header = [merge.AMF_START, merge.AMF_END] + merge.AMF_COLUMNS_FOR_FEWER_OUTPUT
        self.amf_rows = []
        for i in range(4):
            start = self.start + timedelta(minutes=30 * i)
            self.amf_rows.append([
                start.strftime("%Y%m%d%H%M"),
                (start + timedelta(minutes=30)).strftime("%Y%m%d%H%M"),
            ] + [str(i + 1)] * len(merge.AMF_COLUMNS_FOR_FEWER_OUTPUT))
        self.dendro_header = ["tree_id", "ts", "value", "frost", "flags"]
        self.dendro_rows = [[
            "1001t", (self.start + timedelta(minutes=30 * i)).isoformat(),
            str(100 + i) if i < 4 else "NA", "NA", "NA",
        ] for i in range(5)]
        self.save_inputs()

    def save_inputs(self):
        write_csv(self.amf, self.amf_header, self.amf_rows)
        write_csv(self.dendro, self.dendro_header, self.dendro_rows)
        write_csv(self.dendro.with_name(self.dendro.stem + "_metadata.csv"),
                  ["site_id", "project_tz", "utc_offset_min", "reso_min"],
                  [[self.settings.site_id, self.settings.project_tz,
                    self.settings.offset_minutes, self.settings.reso_minutes]])

    def run_merge(self, settings=None):
        return merge.run_merge(self.amf, self.dendro, self.output, settings or self.settings)

    def test_main_uses_configured_project_relative_export_folder(self):
        export_dir = self.root / "dendro_exports"
        export_dir.mkdir()
        self.dendro = export_dir / self.dendro.name
        self.save_inputs()
        env = {
            "PD2ENV_SITE_ID": self.settings.site_id,
            "PD2ENV_PROJECT_TZ": self.settings.project_tz,
            "PD2ENV_UTC_OFFSET_MINUTES": str(self.settings.offset_minutes),
            "PD2ENV_RESO_MINUTES": str(self.settings.reso_minutes),
            "PD2ENV_FLUXNET_ANCHOR": self.settings.anchor,
            "PD2ENV_FLUXNET_FILE": self.amf.name,
            "PD2ENV_DENDRO_INPUT_DIR": export_dir.name,
            "PD2ENV_PYTHON_OUTPUT_DIR": self.output.name,
        }
        with patch.dict("os.environ", env):
            with patch.object(merge, "find_project_root", return_value=self.root):
                merge.main()
        self.assertTrue((self.output / "AMF-combined.csv").is_file())

    def test_both_anchors_preserve_half_hours_and_midnight(self):
        self.dendro_rows.append(["1001b", "2025-06-02T00:00:00-08:00", "200", "NA", "NA"])
        self.save_inputs()
        for anchor in ("start", "end"):
            with self.subTest(anchor=anchor):
                metrics = self.run_merge(replace(self.settings, anchor=anchor))
                aligned = read_csv(self.output / "AMF-aligned.csv")
                full = read_csv(self.output / "AMF-combined.csv")
                reduced = read_csv(self.output / "AMF-combined-dendro-only-varsubset.csv")
                by_time = {row["ts"]: row for row in full}
                self.assertEqual(len(aligned), 4)
                self.assertEqual(len(full), 5)
                self.assertEqual(len(reduced), 4)
                self.assertEqual(metrics["matched_grid_timestamps"], 4)
                for i, row in enumerate(aligned):
                    key = row[merge.AMF_START if anchor == "start" else merge.AMF_END]
                    self.assertEqual(by_time[key]["TA_F"], str(i + 1))
                    self.assertEqual(by_time[key][merge.AMF_START], row[merge.AMF_START])
                    self.assertEqual(by_time[key][merge.AMF_END], row[merge.AMF_END])
                midnight = "2025-06-02T00:00:00-08:00"
                self.assertEqual(by_time[midnight]["TA_F"], "3" if anchor == "start" else "2")
                self.assertEqual(by_time[midnight]["1001b_value"], "200")
                self.assertEqual(by_time[midnight]["1001t_value"], "102")
                self.assertIn(merge.AMF_END, reduced[0])
                self.assertEqual(read_csv(self.output / "alignment_coverage.csv")[0]["matched_grid_timestamps"], "4")

    def test_hourly_dendro_still_keeps_every_fluxnet_row(self):
        self.settings = replace(self.settings, reso_minutes=60)
        self.dendro_rows = self.dendro_rows[::2]
        self.save_inputs()
        self.run_merge()
        self.assertEqual(len(read_csv(self.output / "AMF-aligned.csv")), 4)
        self.assertEqual(len(read_csv(self.output / "AMF-combined.csv")), 5)

    def test_bad_inputs_do_not_replace_completed_outputs(self):
        self.run_merge()
        final = self.output / "AMF-combined.csv"
        original = final.read_bytes()
        bad_cases = [
            ("duplicate dendro", lambda: self.dendro_rows.append(self.dendro_rows[0])),
            ("duplicate fluxnet", lambda: self.amf_rows.append(self.amf_rows[-1])),
            ("off-grid dendro", lambda: self.dendro_rows[0].__setitem__(1, "2025-06-01T23:15:00-08:00")),
            ("incorrect offset", lambda: self.dendro_rows[0].__setitem__(1, "2025-06-01T23:00:00+00:00")),
            ("invalid interval", lambda: self.amf_rows[0].__setitem__(1, "202506020000")),
        ]
        for name, change in bad_cases:
            with self.subTest(case=name):
                old_amf = [row.copy() for row in self.amf_rows]
                old_dendro = [row.copy() for row in self.dendro_rows]
                change()
                self.save_inputs()
                with self.assertRaises(ValueError):
                    self.run_merge()
                self.assertEqual(final.read_bytes(), original)
                self.amf_rows, self.dendro_rows = old_amf, old_dendro
        self.save_inputs()
        with self.assertRaisesRegex(ValueError, "metadata differs"):
            self.run_merge(replace(self.settings, reso_minutes=60))
        self.amf_header[-1] = "unselected_column"
        self.save_inputs()
        with self.assertRaisesRegex(ValueError, "missing columns"):
            self.run_merge()
        self.assertEqual(final.read_bytes(), original)
        self.amf_header[-1] = merge.AMF_COLUMNS_FOR_FEWER_OUTPUT[-1]
        self.amf = self.output / "AMF-aligned.csv"
        self.save_inputs()
        raw_bytes = self.amf.read_bytes()
        with self.assertRaisesRegex(ValueError, "overwrite an input"):
            self.run_merge()
        self.assertEqual(self.amf.read_bytes(), raw_bytes)

    def test_no_overlap_and_other_fixed_zone(self):
        self.dendro_rows = [[r[0], r[1].replace("2025", "2030"), *r[2:]] for r in self.dendro_rows]
        self.save_inputs()
        with self.assertRaisesRegex(ValueError, "No overlapping"):
            self.run_merge()
        utc = replace(self.settings, project_tz="UTC", offset_minutes=0)
        self.assertEqual(merge.parse_timestamp("2025-06-02T00:00:00Z", utc).utcoffset(), timedelta(0))
        with self.assertRaisesRegex(ValueError, "anchor"):
            replace(self.settings, anchor="middle")
        self.settings = utc
        self.dendro_rows = [[r[0], r[1].replace("2030", "2025").replace("-08:00", "+00:00"),
                             *r[2:]] for r in self.dendro_rows]
        self.save_inputs()
        self.run_merge()
        self.assertTrue(read_csv(self.output / "AMF-aligned.csv")[0][merge.AMF_START].endswith("+00:00"))


if __name__ == "__main__":
    unittest.main()
