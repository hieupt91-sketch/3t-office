"""P16 XLSX save fidelity: untouched custom row heights keep Excel's exact points (no pixel
rounding); media parts no relationship targets are not written (saved files doubled in size)."""
from __future__ import annotations

import io
import unittest
import zipfile

from adapters.libreoffice.common import ooxml_zip_patch as patcher


def package(entries: dict[str, bytes | str]) -> bytes:
    out = io.BytesIO()
    with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as zf:
        for name, data in entries.items():
            zf.writestr(name, data)
    return out.getvalue()


class SheetUnreferencedMediaTests(unittest.TestCase):
    def test_orphan_media_dropped_referenced_media_kept(self):
        rels = (
            '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
            '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" '
            'Target="../media/vnosrc_image1.png"/></Relationships>'
        )
        xlsx = package({
            "xl/drawings/drawing1.xml": "<xdr:wsDr/>",
            "xl/drawings/_rels/drawing1.xml.rels": rels,
            "xl/media/vnosrc_image1.png": b"src",
            "xl/media/image1.png": b"libreoffice copy",
            "xl/media/image2.png": b"vml",
            "xl/drawings/_rels/vmlDrawing1.vml.rels": rels.replace("vnosrc_image1.png", "image2.png"),
        })
        replacements: dict = {}
        patcher._drop_unreferenced_media_step(xlsx, replacements)
        self.assertEqual(replacements, {"xl/media/image1.png": None})

    def test_dropped_media_override_removed_from_content_types(self):
        types = (
            '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
            '<Default Extension="xml" ContentType="application/xml"/>'
            '<Override PartName="/xl/media/image1.png" ContentType="image/png"/>'
            '<Override PartName="/xl/media/image2.png" ContentType="image/png"/></Types>'
        )
        rels = '<Relationships><Relationship Id="r" Target="../media/image2.png"/></Relationships>'
        xlsx = package({
            "[Content_Types].xml": types, "xl/drawings/_rels/drawing1.xml.rels": rels,
            "xl/media/image1.png": b"orphan", "xl/media/image2.png": b"used",
        })
        replacements: dict = {}
        patcher._drop_unreferenced_media_step(xlsx, replacements)
        self.assertIsNone(replacements["xl/media/image1.png"])
        self.assertNotIn("/xl/media/image1.png", replacements["[Content_Types].xml"])
        self.assertIn("/xl/media/image2.png", replacements["[Content_Types].xml"])

    def test_media_referenced_by_pending_replacement_rels_is_kept(self):
        xlsx = package({"xl/media/image1.png": b"x", "xl/drawings/_rels/drawing1.xml.rels": "<Relationships/>"})
        replacements = {"xl/drawings/_rels/drawing1.xml.rels": '<Relationships><Relationship Id="r" Target="../media/image1.png"/></Relationships>'}
        patcher._drop_unreferenced_media_step(xlsx, replacements)
        self.assertNotIn("xl/media/image1.png", replacements)


SOURCE = (
    '<worksheet><sheetData>'
    '<row r="1" ht="17.1" customHeight="1"><c r="A1"/></row>'
    '<row r="2" ht="33.75" customHeight="1"><c r="A2"/></row>'
    '<row r="3" ht="15"><c r="A3"/></row>'
    '</sheetData></worksheet>'
)
SAVED = (
    '<worksheet><sheetData>'
    '<row r="1" ht="16.5" customHeight="1"><c r="A1"/></row>'
    '<row r="2" ht="40" customHeight="1"><c r="A2"/></row>'
    '<row r="3" ht="15"><c r="A3"/></row>'
    '</sheetData></worksheet>'
)


def cm(pt: float) -> float:
    return pt * 2.54 / 72


class SheetRowHeightSnapTests(unittest.TestCase):
    def test_pixel_rounded_height_snaps_back_to_source_points(self):
        heights = {1: cm(16.5), 2: cm(40.0)}  # app: 22 px for the 17.1 pt row; row 2 really resized
        out = patcher._restore_row_heights(SAVED, heights, patcher._source_custom_row_heights(SOURCE))
        self.assertIn('<row r="1" ht="17.1" customHeight="1">', out)
        self.assertIn('<row r="2" ht="40.00" customHeight="1">', out)
        self.assertIn('<row r="3" ht="15">', out)

    def test_neighbour_height_after_row_insert_is_not_snapped(self):
        # Row inserted above: saved row 1 now holds the 16.5 pt row; the source row 1 was 15.8 pt.
        source = '<worksheet><sheetData><row r="1" ht="15.8" customHeight="1"/></sheetData></worksheet>'
        out = patcher._restore_row_heights(
            '<worksheet><sheetData><row r="1" ht="16.5" customHeight="1"/></sheetData></worksheet>',
            {1: cm(16.5)}, patcher._source_custom_row_heights(source),
        )
        self.assertIn('ht="16.50"', out)

    def test_without_source_keeps_previous_behaviour(self):
        out = patcher._restore_row_heights(SAVED, {1: cm(16.5)})
        self.assertIn('<row r="1" ht="16.50" customHeight="1">', out)


if __name__ == "__main__":
    unittest.main()
