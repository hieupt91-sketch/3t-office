"""Mục lục của tệp gốc: lưu lại vẫn là một trường TOC bao mọi dòng, dòng nào cũng còn tab và số trang tự cập nhật."""
import re
import unittest

from adapters.libreoffice.common import ooxml_zip_patch as patcher


def char(kind):
    return f'<w:r><w:fldChar w:fldCharType="{kind}"/></w:r>'


def code(text):
    return f'<w:r><w:instrText xml:space="preserve"> {text} </w:instrText></w:r>'


def entry(text, page, opening=""):
    return (f'<w:p>{opening}<w:r><w:t>{text}</w:t></w:r><w:r><w:tab/></w:r>{char("begin")}{code("PAGEREF _Toc" + page)}'
            f'{char("separate")}<w:r><w:t>{page}</w:t></w:r>{char("end")}</w:p>')


OPENING = char("begin") + code('TOC \\o "1-3" \\h') + char("separate")
NAMES = [("Chương một", "1"), ("Mục A", "2"), ("Chương hai", "9")]


def flat(texts):
    return "<w:body>" + "".join(f"<w:p><w:r><w:t>{text}</w:t></w:r></w:p>" for text in texts) + "</w:body>"


class SourceTocTests(unittest.TestCase):
    def source(self, tail):
        entries = "".join(entry(name, page, OPENING if index == 0 else "") for index, (name, page) in enumerate(NAMES))
        return f"<w:body>{entries}<w:p>{char('end')}{tail}</w:p></w:body>"

    def fields(self, xml):
        depth = 0
        spans = []
        for paragraph in re.findall(r"<w:p>.*?</w:p>", xml):
            for kind in re.findall(r'fldCharType="(begin|end)"', paragraph):
                depth += 1 if kind == "begin" else -1
            spans.append(depth)
        return spans

    def test_field_covers_every_entry_and_entries_keep_page_fields(self):
        saved = flat(["Chương một 1", "Mục A 2", "Chương hai 9", "Chương một", "Nội dung"])
        out = patcher._writer_restore_source_toc(saved, self.source("<w:r><w:t>Chương một</w:t></w:r>"))
        self.assertEqual(self.fields(out), [1, 1, 0, 0, 0])
        self.assertEqual((out.count("PAGEREF"), out.count("<w:tab/>"), len(re.findall(r"\bTOC \\", out))), (3, 3, 1))

    def test_edited_entry_keeps_the_new_text(self):
        saved = flat(["Chương một 1", "Mục A sửa 2", "Chương hai 9"])
        out = patcher._writer_restore_source_toc(saved, self.source(""))
        self.assertIn("Mục A sửa 2", out)
        self.assertEqual(self.fields(out), [1, 1, 0])

    def test_deleted_toc_is_not_brought_back(self):
        saved = flat(["Nội dung"])
        self.assertEqual(patcher._writer_restore_source_toc(saved, self.source("")), saved)


if __name__ == "__main__":
    unittest.main()
