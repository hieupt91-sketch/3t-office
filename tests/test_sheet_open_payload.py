"""Python tests for fused Sheet payload construction and bounded FODS sessions."""

import base64
import json
import os
import tempfile
import time
import unittest
import zlib
from pathlib import Path
from unittest.mock import patch

import main
from adapters.libreoffice.sheet import sheet_open_payload
from adapters.libreoffice.sheet.sheet_open_payload import build_sheet_open_payload


ROOT = Path(__file__).resolve().parents[1]
SAMPLES = ROOT / "tests" / "fixtures" / "real-office-samples"


class SheetOpenPayloadTests(unittest.TestCase):
    def test_payload_flag_is_off_unless_explicitly_enabled(self):
        with patch.dict(os.environ, {}, clear=True):
            self.assertFalse(main._sheet_open_payload_enabled())
        for value in ("", "0", "false", "off"):
            with patch.dict(os.environ, {"SHEET_OPEN_PAYLOAD": value}, clear=True):
                self.assertFalse(main._sheet_open_payload_enabled(), value)
        for value in ("1", "true", "yes", "on"):
            with patch.dict(os.environ, {"SHEET_OPEN_PAYLOAD": value}, clear=True):
                self.assertTrue(main._sheet_open_payload_enabled(), value)

    def test_payload_path_is_default_for_every_size_with_explicit_rollback(self):
        # 20/11/2026: đường nạp nhanh thành mặc định cho MỌI cỡ sổ (27/27 tệp khách đạt
        # diffs=0). `SHEET_OPEN_PAYLOAD=0` là cờ hoàn tác về đường FODS/DOM cũ.
        with patch.dict(os.environ, {}, clear=True):
            self.assertTrue(main._should_use_sheet_open_payload("x" * 1024))
            self.assertTrue(
                main._should_use_sheet_open_payload(
                    "x" * (main._SHEET_LARGE_FODS_CHARS + 1)
                )
            )
        with patch.dict(os.environ, {"SHEET_OPEN_PAYLOAD": "1"}, clear=True):
            self.assertTrue(main._should_use_sheet_open_payload("tiny"))
        for value in ("0", "false", "off", "no"):
            with patch.dict(os.environ, {"SHEET_OPEN_PAYLOAD": value}, clear=True):
                self.assertFalse(main._should_use_sheet_open_payload("tiny"), value)

    def test_fused_pass_matches_existing_final_xf_transform_and_record_counts(self):
        fods_path = SAMPLES / "src" / "sample-sheet.fods"
        xlsx_path = SAMPLES / "sample-sheet.xlsx"
        with fods_path.open("r", encoding="utf-8", newline="") as handle:
            fods = handle.read()
        xlsx = xlsx_path.read_bytes()
        patcher = main._ooxml_zip_patch()
        patcher._INDEX_MEMO.clear()

        expected = patcher.reoverlay_sheet_xf_indices(xlsx, fods)
        actual, payload = build_sheet_open_payload(xlsx, fods, patcher)

        self.assertEqual(actual, expected)
        self.assertEqual(payload["format"], "vno.sheet.payload.v2")
        self.assertGreater(payload["sheets"], 0)
        self.assertGreater(payload["rows"], 0)
        records = [
            json.loads(line)
            for line in zlib.decompress(base64.b64decode(payload["rowsDeflateBase64"])).decode("utf-8").splitlines()
        ]
        self.assertEqual(payload["sheets"], sum(record[0] == "sheet" for record in records))
        self.assertEqual(payload["rows"], sum(record[0] == "row-xml" for record in records))

    def test_p1b_parallel_blocks_are_byte_identical_to_sequential_payload(self):
        fods = (SAMPLES / "src" / "sample-sheet.fods").read_text(
            encoding="utf-8"
        )
        xlsx = (SAMPLES / "sample-sheet.xlsx").read_bytes()
        patcher = main._ooxml_zip_patch()
        patcher._INDEX_MEMO.clear()
        expected_fods, expected_payload = build_sheet_open_payload(xlsx, fods, patcher)
        patcher._INDEX_MEMO.clear()
        with patch.object(sheet_open_payload, "_P1B_LARGE_FODS_CHARS", 1):
            actual_fods, actual_payload = build_sheet_open_payload(xlsx, fods, patcher)
        self.assertEqual(actual_fods, expected_fods)
        # The parallel path deflates each block in its worker and splices the pieces (sync-flushed), so the
        # compressed bytes differ from the sequential stream by design; the decoded records, the zlib checksum
        # (zlib.decompress verifies it) and every other field must still be identical.
        def decoded(payload):
            return zlib.decompress(base64.b64decode(payload["rowsDeflateBase64"]))

        self.assertEqual(decoded(actual_payload), decoded(expected_payload))
        self.assertEqual(
            {key: value for key, value in actual_payload.items() if key != "rowsDeflateBase64"},
            {key: value for key, value in expected_payload.items() if key != "rowsDeflateBase64"},
        )

    def test_spliced_deflate_segments_form_one_valid_zlib_stream(self):
        sink = sheet_open_payload._PayloadRows()
        sink.begin_sheet("A")
        for index in range(3):
            lines = "".join(
                json.dumps(["row-xml", f"<table:table-row>{index}-{row}</table:table-row>"], separators=(",", ":")) + "\n"
                for row in range(2000)
            ).encode("utf-8")
            sink.add_segment(*sheet_open_payload.deflate_segment(lines), 2000)
            sink.add_row(f"<table:table-row>tail-{index}</table:table-row>")
        sink.end_sheet()
        records = zlib.decompress(sink.finish()).decode("utf-8").splitlines()
        self.assertEqual(sink.rows, 3 * 2001)
        self.assertEqual(records[0], '["sheet","A"]')
        self.assertEqual(records[-1], '["end-sheet"]')
        self.assertEqual(records[2001], '["row-xml","<table:table-row>tail-0</table:table-row>"]')
        self.assertEqual(len(records), 2 + 3 * 2001)

    def test_fallback_session_is_opaque_private_retrievable_and_released(self):
        with tempfile.TemporaryDirectory() as temp_dir, patch("main._user_data_dir", return_value=Path(temp_dir)):
            api = main.VnOfficeApi(app_kind="sheet")
            open_id = api._store_sheet_open_fallback("<spreadsheet>full model</spreadsheet>", "C:/work/book.xlsx", "<workbook/>")
            self.assertNotIn("/", open_id)
            self.assertNotIn("\\", open_id)
            self.assertEqual(len(api._sheet_open_sessions), 1)

            fallback = api._read_sheet_open_fallback(open_id)
            self.assertEqual(fallback["status"], "ok")
            self.assertEqual(fallback["content"], "<spreadsheet>full model</spreadsheet>")
            self.assertEqual(fallback["fileName"], "book.xlsx")
            self.assertEqual(fallback["sourcePath"], "C:/work/book.xlsx")
            self.assertEqual(fallback["ooxmlWorkbookXml"], "<workbook/>")
            self.assertNotIn("path", fallback)
            self.assertTrue(api.release_sheet_open_fallback(open_id))
            self.assertFalse(api._sheet_open_sessions)
            self.assertEqual(api._read_sheet_open_fallback(open_id)["status"], "error")

    def test_expired_fallback_session_is_deleted(self):
        with tempfile.TemporaryDirectory() as temp_dir, patch("main._user_data_dir", return_value=Path(temp_dir)):
            api = main.VnOfficeApi(app_kind="sheet")
            open_id = api._store_sheet_open_fallback("old FODS", "C:/work/old.xlsx", None)
            entry = api._sheet_open_sessions[open_id]
            entry["expires_at"] = time.monotonic() - 1
            path = Path(entry["path"])
            api._prune_sheet_open_sessions()
            self.assertFalse(path.exists())
            self.assertNotIn(open_id, api._sheet_open_sessions)


class SheetOpenPayloadChartTests(unittest.TestCase):
    def test_chart_frame_survives_in_support_xml(self):
        fods = (SAMPLES / "src" / "sample-sheet-charts.fods").read_text(encoding="utf-8")
        xlsx = (SAMPLES / "sample-sheet-charts.xlsx").read_bytes()
        patcher = main._ooxml_zip_patch()
        patcher._INDEX_MEMO.clear()
        _final, payload = build_sheet_open_payload(xlsx, fods, patcher)
        support = payload["supportXml"]
        # Regression: the chart <draw:frame> is anchored inside a cell and its
        # embedded spreadsheet's nested <table:table>/<table:table-row> made the
        # non-recursive splitters shred it out of support_xml, so the chart was
        # neither rendered on open nor re-emitted on save (verified on 0.9.18 via
        # CDP). It must now reach support_xml so _attachImportedCharts imports it.
        self.assertIn("<chart:chart", support)
        self.assertIn("<draw:frame", support)
        self.assertEqual(support.count("</draw:frame>"), support.count("<draw:frame"))

    def test_extract_chart_frames_depth_counts_embedded_tables(self):
        frame = (
            '<draw:frame draw:name="C"><draw:object>'
            "<office:document><office:body><office:chart>"
            '<chart:chart chart:class="chart:bar"/></office:chart>'
            "<table:table><table:table-row><table:table-cell/></table:table-row></table:table>"
            "</office:body></office:document></draw:object></draw:frame>"
        )
        doc = "<office:spreadsheet><table:table>" + frame + "</table:table></office:spreadsheet>"
        extracted = sheet_open_payload._extract_chart_frames(doc)
        self.assertEqual(extracted.count("<draw:frame"), 1)
        self.assertTrue(extracted.strip().endswith("</draw:frame>"))
        self.assertIn("<chart:chart", extracted)
        self.assertEqual(
            sheet_open_payload._extract_chart_frames(
                '<draw:frame><draw:image xlink:href="p.png"/></draw:frame>'
            ),
            "",
        )

    def test_support_restore_is_idempotent_when_chart_already_intact(self):
        # A chart frame the splitters left intact in support (e.g. anchored in
        # <table:shapes>) must NOT be inserted a second time: the restore matches it
        # by series-range signature and skips it, so support keeps exactly one frame.
        chart = (
            '<draw:frame draw:name="C"><draw:object>'
            "<office:document><office:body><office:chart><chart:chart chart:class=\"chart:bar\">"
            '<chart:plot-area><chart:series chart:values-cell-range-address="S.B2:S.B5"/>'
            "</chart:plot-area></chart:chart></office:chart></office:body></office:document>"
            "</draw:object></draw:frame>"
        )
        source = "<office:spreadsheet><table:table>" + chart + "</table:table></office:spreadsheet>"
        support_intact = (
            "<office:document><office:body><office:spreadsheet><table:shapes>"
            + chart
            + "</table:shapes></office:spreadsheet></office:body></office:document>"
        )
        restored = sheet_open_payload._support_with_chart_frames(support_intact, source)
        self.assertEqual(restored, support_intact)  # unchanged — no duplicate
        self.assertEqual(restored.count("<chart:chart"), 1)

    def test_support_restore_inserts_only_the_missing_chart(self):
        # Two different charts in source; one already present in support, one shredded.
        # Only the shredded one is restored (matched by its own series range).
        def frame(name, rng):
            return (
                f'<draw:frame draw:name="{name}"><draw:object><office:document><office:body>'
                f'<office:chart><chart:chart chart:class="chart:bar"><chart:plot-area>'
                f'<chart:series chart:values-cell-range-address="{rng}"/></chart:plot-area>'
                "</chart:chart></office:chart></office:body></office:document></draw:object></draw:frame>"
            )
        source = "<office:spreadsheet>" + frame("A", "S.B2:S.B5") + frame("B", "S.C2:S.C5") + "</office:spreadsheet>"
        support = (
            "<office:document><office:body><office:spreadsheet>"
            + frame("A", "S.B2:S.B5")
            + "</office:spreadsheet></office:body></office:document>"
        )
        restored = sheet_open_payload._support_with_chart_frames(support, source)
        self.assertEqual(restored.count("<chart:chart"), 2)
        self.assertIn("S.C2:S.C5", restored)
        self.assertEqual(restored.count("S.B2:S.B5"), 1)  # the intact one not duplicated


if __name__ == "__main__":
    unittest.main()
