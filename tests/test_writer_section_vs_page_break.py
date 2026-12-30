"""Lưu DOCX nhiều mục: dấu ngắt trang của người dùng không được biến thành ngắt mục (từng sinh thêm một mục, một trang)."""
import unittest

from adapters.libreoffice.common import ooxml_zip_patch as patcher

BREAK = '<w:r><w:br w:type="page"/></w:r>'
SECT = '<w:sectPr><w:pgSz w:w="12240" w:h="15840"/></w:sectPr>'


def p(text="", ppr="", tail=""):
    return f"<w:p>{f'<w:pPr>{ppr}</w:pPr>' if ppr else ''}<w:r><w:t>{text}</w:t></w:r>{tail}</w:p>"


def body(*paragraphs):
    return f"<w:document><w:body>{''.join(paragraphs)}{SECT}</w:body></w:document>"


SOURCE = body(p("cuối trang một", tail=BREAK), p("đầu trang hai"), p("hết mục"), p("", SECT), p("ngang"))


class SectionVersusPageBreakTests(unittest.TestCase):
    def restore(self, converted, source=SOURCE):
        return patcher._restore_mid_document_sections(converted, source, {}, {}, 1)[0]

    def test_break_stays_a_break_when_the_section_is_already_there(self):
        converted = body(p("cuối trang một", tail=BREAK), p("đầu trang hai"), p("hết mục", SECT), p("ngang"))
        self.assertEqual(self.restore(converted), converted)

    def test_section_goes_to_its_own_boundary_not_the_first_manual_break(self):
        converted = body(p("cuối trang một", tail=BREAK), p("đầu trang hai"), p("hết mục", tail=BREAK), p("ngang"))
        out = self.restore(converted)
        self.assertIn(p("cuối trang một", tail=BREAK), out)
        self.assertIn(p("hết mục", SECT), out.replace("<w:r></w:r>", ""))

    def test_break_before_the_next_paragraph_is_manual_too(self):
        source = body(p("trước"), p("đầu trang", "<w:pageBreakBefore/>"), p("hết mục"), p("", SECT), p("ngang"))
        converted = body(p("trước", tail=BREAK), p("đầu trang"), p("hết mục", tail=BREAK), p("ngang"))
        self.assertIn(p("trước", tail=BREAK), self.restore(converted, source))


if __name__ == "__main__":
    unittest.main()
