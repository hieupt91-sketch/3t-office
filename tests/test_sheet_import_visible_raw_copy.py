"""P7: make_all_sheets_visible_for_import chép thô thành viên không đổi thay vì nén lại cả gói."""
from __future__ import annotations

import io
import os
import sys
import unittest
import zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "adapters", "libreoffice", "common"))

import ooxml_zip_patch as patcher  # noqa: E402

WORKBOOK = (
    '<?xml version="1.0" encoding="UTF-8"?><workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
    '<sheets><sheet name="A" sheetId="1" r:id="rId1"/><sheet name="B" sheetId="2" state="hidden" r:id="rId2"/>'
    '<sheet name="Ẩn" sheetId="3" state="veryHidden" r:id="rId3"/></sheets></workbook>'
)


def _xlsx(compress=zipfile.ZIP_DEFLATED, extra_dir=False):
    buf = io.BytesIO()
    with zipfile.ZipFile(buf, "w", compression=compress) as z:
        z.writestr("[Content_Types].xml", "<Types/>")
        if extra_dir:
            z.writestr("xl/media/", b"")
        z.writestr("xl/workbook.xml", WORKBOOK)
        z.writestr("xl/worksheets/sheet1.xml", "<worksheet>" + "<row/>" * 5000 + "</worksheet>")
        z.writestr("xl/media/ảnh 1.png", os.urandom(4096))
        z.writestr("xl/stored.bin", b"x" * 1000, compress_type=zipfile.ZIP_STORED)
    return buf.getvalue()


def _members(data):
    with zipfile.ZipFile(io.BytesIO(data)) as z:
        assert z.testzip() is None
        return [(i.filename, z.read(i.filename)) for i in z.infolist()]


class ImportVisibleRawCopyTests(unittest.TestCase):
    def test_same_members_as_the_old_rebuild(self):
        for extra_dir in (False, True):
            src = _xlsx(extra_dir=extra_dir)
            fast = patcher.make_all_sheets_visible_for_import(src)
            old = patcher.patch_ooxml_zip(
                src, {"xl/workbook.xml": WORKBOOK.replace(' state="hidden"', "").replace(' state="veryHidden"', "")}
            )
            self.assertEqual(_members(fast), _members(old))
            self.assertNotIn(b"state=", dict(_members(fast))["xl/workbook.xml"])

    def test_unchanged_members_keep_their_compressed_bytes(self):
        src = _xlsx()
        fast = patcher.make_all_sheets_visible_for_import(src)
        with zipfile.ZipFile(io.BytesIO(src)) as a, zipfile.ZipFile(io.BytesIO(fast)) as b:
            for name in ("xl/worksheets/sheet1.xml", "xl/media/ảnh 1.png", "xl/stored.bin"):
                ia, ib = a.getinfo(name), b.getinfo(name)
                self.assertEqual((ia.compress_type, ia.compress_size, ia.CRC), (ib.compress_type, ib.compress_size, ib.CRC))

    def test_no_hidden_sheet_returns_input_unchanged(self):
        src = _xlsx()
        plain = patcher.patch_ooxml_zip(src, {"xl/workbook.xml": WORKBOOK.replace(' state="hidden"', "").replace(' state="veryHidden"', "")})
        self.assertIs(patcher.make_all_sheets_visible_for_import(plain), plain)

    def test_falls_back_when_raw_copy_is_not_possible(self):
        src = _xlsx()
        self.assertIsNone(patcher._replace_zip_entry_copying_raw(src, "khong/co.xml", b""))
        broken = bytearray(src)
        with zipfile.ZipFile(io.BytesIO(src)) as z:
            off = z.getinfo("xl/stored.bin").header_offset
        broken[off:off + 4] = b"XXXX"   # header cục bộ hỏng → không chép thô
        self.assertIsNone(patcher._replace_zip_entry_copying_raw(bytes(broken), "xl/workbook.xml", b"<w/>"))


if __name__ == "__main__":
    unittest.main()
