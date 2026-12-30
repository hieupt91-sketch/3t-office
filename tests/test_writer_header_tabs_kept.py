"""Đầu/chân trang chia bằng Tab: sửa thân tài liệu không làm mất chữ, sửa một phần chỉ đổi đúng phần đó."""
import re
import unittest

from adapters.libreoffice.common import ooxml_zip_patch as patcher

TAB = '<span class="vno-tab-character">\t</span>'
FIELD = ('<w:r><w:fldChar w:fldCharType="begin"/></w:r><w:r><w:instrText> PAGE </w:instrText></w:r><w:r><w:fldChar w:fldCharType="separate"/></w:r>'
         '<w:r><w:t>7</w:t></w:r><w:r><w:fldChar w:fldCharType="end"/></w:r>')
PAGE = '<span data-vno-field="PAGE">1</span>'
PART = ('<w:hdr><w:p><w:r><w:rPr><w:b/></w:rPr><w:t>Trái</w:t></w:r><w:r><w:tab/><w:t>Giữa &amp; hai</w:t><w:tab/></w:r>'
        f'<w:r><w:t xml:space="preserve">Trang </w:t></w:r>{FIELD}</w:p><w:p><w:r><w:t>Dòng hai</w:t></w:r></w:p></w:hdr>')


def zone(left="Trái", mid="Giữa &amp; hai", right="Trang ", second="Dòng hai"):
    return f"<p><b>{left}</b>{TAB}{mid}{TAB}{right}{PAGE}</p>\n<p>{second}</p>"


class HeaderTabsTests(unittest.TestCase):
    def patched(self, html):
        return patcher._writer_patch_header_footer_text(PART.encode(), "header", html).decode()

    def test_untouched_zone_is_recognised_despite_cached_page_number(self):
        self.assertTrue(patcher._writer_zone_unchanged(PART, zone()))
        self.assertFalse(patcher._writer_zone_unchanged(PART, zone(mid="Giữa")))
        self.assertFalse(patcher._writer_zone_unchanged(PART, zone().replace(PAGE, "")))

    def test_editing_one_cell_changes_only_that_cell(self):
        self.assertEqual(self.patched(zone(mid="Mới")), PART.replace("Giữa &amp; hai", "Mới"))
        self.assertEqual(self.patched(zone(second="Khác")), PART.replace("Dòng hai", "Khác"))
        self.assertEqual(self.patched(zone(right="Tờ ")), PART.replace("Trang ", "Tờ "))

    def test_clearing_a_cell_keeps_the_others(self):
        out = self.patched(zone(mid=""))
        self.assertEqual(re.findall(r"<w:t\b[^>]*>([^<]*)", out), ["Trái", "", "Trang ", "7", "Dòng hai"])


if __name__ == "__main__":
    unittest.main()
