"""Dấu Tab giữa dòng của tệp Word: có trong HTML mở lên, đứng đúng chỗ, không lẫn với chỗ LibreOffice xuống dòng."""
import re
import unittest

from adapters.libreoffice.common import ooxml_zip_patch as patcher

TAB = patcher.WRITER_TAB_SPAN


def paragraph(*runs):
    return "<w:p>" + "".join(f"<w:r>{run}</w:r>" for run in runs) + "</w:p>"


def text(value):
    return f'<w:t xml:space="preserve">{value}</w:t>'


class SourceTabTests(unittest.TestCase):
    def place(self, source, inner):
        return patcher._run_fx_place_tabs(inner, patcher._run_fx_source_tabs(source))

    def test_tab_between_words_and_in_formatted_run(self):
        source = paragraph(text("Họ tên"), "<w:tab/>", text("Phòng &amp; ban"), "<w:tab/><w:tab/>", text("Số"))
        self.assertEqual(self.place(source, "Họ\ntên\t<b>Phòng &amp; ban</b>\t\tSố"),
                         f"Họ\ntên{TAB}<b>Phòng &amp; ban</b>{TAB}{TAB}Số")

    def test_leading_tab_and_tab_after_line_break(self):
        source = paragraph("<w:tab/>", text("một"), "<w:br/><w:tab/>", text("hai"))
        self.assertEqual(self.place(source, "\n\tmột<br/>\n\thai"), f"{TAB}một<br/>{TAB}hai")

    def test_paragraph_without_tab_is_unchanged(self):
        self.assertEqual(self.place(paragraph(text("một hai")), "\n\tmột\nhai"), "\n\tmột\nhai")

    def test_box_marker_next_to_a_tab_survives(self):
        # \x1d là khoảng trắng theo Python: mất dấu này thì chữ của hộp nhảy sang hộp khác.
        source = paragraph(text("số"), "<w:tab/>", text("hai"))
        self.assertEqual(self.place(source, "số\t\x1dhai").replace(TAB, "\t"), "số\t\x1dhai")


class AnchorTests(unittest.TestCase):
    def test_toc_line_keeps_a_frame_parked_in_it(self):
        field = '<w:r><w:fldChar w:fldCharType="%s"/></w:r>'
        source = ("<w:body><w:p>" + field % "begin" + '<w:r><w:instrText> TOC \\o "1-3" </w:instrText></w:r>' + field % "separate"
                  + "<w:r><w:t>Chương một</w:t></w:r><w:r><w:tab/></w:r><w:r><w:t>1</w:t></w:r>" + field % "end" + "</w:p></w:body>")
        frame = ("<w:r><w:drawing><wp:anchor><w:txbxContent><w:p><w:r><w:t>hộp</w:t></w:r></w:p></w:txbxContent></wp:anchor>"
                 "</w:drawing></w:r>")
        out = patcher._writer_restore_source_toc(
            f"<w:body><w:p>{frame}<w:r><w:t>Chương một 1</w:t></w:r></w:p></w:body>", source)
        self.assertEqual((out.count("<w:p>"), out.count("</w:p>"), out.count("hộp"), len(re.findall(r"\bTOC ", out))), (2, 2, 1, 1))
        self.assertIn(frame, out)


if __name__ == "__main__":
    unittest.main()
