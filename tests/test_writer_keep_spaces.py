"""Các dấu cách liền nhau trong đoạn đến từ tệp phải còn nguyên khi lưu qua bộ đọc HTML của LibreOffice."""
import io
import sys
import unittest
import zipfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from adapters.libreoffice.common import ooxml_zip_patch as patcher

P = '<p style="x" data-vno-pfx="pst=-">'


class WriterKeepSpacesTests(unittest.TestCase):
    def mark(self, body, opening=P):
        out = patcher.mark_writer_spaces(f"{opening}{body}</p>", "_")
        self.assertTrue(out.startswith(opening))
        return out[len(opening):-4]

    def test_runs_leading_and_trailing_spaces(self):
        self.assertEqual(self.mark("Nơi nhận:   Lưu"), "Nơi nhận:___Lưu")
        self.assertEqual(self.mark("  thụt"), "__thụt")
        self.assertEqual(self.mark("một hai"), "một hai")
        self.assertEqual(self.mark("a <b> b </b>\n"), "a_<b>_b_</b>")
        self.assertEqual(self.mark("a <br/>\n b"), "a_<br/>_b")

    def test_line_wraps_written_by_libreoffice_count_as_one_space(self):
        self.assertEqual(self.mark("\nmột\nhai\n"), "một\nhai")
        self.assertEqual(self.mark("\n\t\t\tdấu\n\t\t\t cách"), "dấu__cách")

    def test_line_breaks_around_images_are_layout(self):
        for source, expected in (("\nA<img>\nB", "A<img>B"), ("A \n<img>\nB", "A <img>B"), ("A<img>\n\nB", "A<img>\nB"),
                                 ("A  \n<img>\n\n B", "A__<img>__B"), ("A<img>\n<img>\nB", "A<img><img>B"), ("A\n<img>\nB", "A\n<img>B")):
            self.assertEqual(self.mark(source), expected)

    def test_tabs_empty_paragraphs_and_app_html_are_untouched(self):
        self.assertEqual(self.mark("x\ty"), "x\ty")
        self.assertEqual(self.mark("\n\t\t<br/>\n\n\t\t"), "\n\t\t<br/>\n\n\t\t")
        self.assertEqual(self.mark("\n      chữ  do ứng dụng dựng\n    ", "<p>"), "\n      chữ  do ứng dụng dựng\n    ")

    def test_mark_is_never_a_character_of_the_document(self):
        first, second = patcher.WRITER_SPACE_MARKS[:2]
        self.assertEqual(patcher.writer_space_mark("<p>a</p>"), first)
        self.assertEqual(patcher.writer_space_mark(f"<p>{first}</p>"), second)
        self.assertIsNone(patcher.writer_space_mark("".join(patcher.WRITER_SPACE_MARKS)))

    def test_marks_become_preserved_spaces(self):
        mark = patcher.WRITER_SPACE_MARKS[0]
        out = io.BytesIO()
        with zipfile.ZipFile(out, "w") as package:
            package.writestr("word/document.xml", f"<w:p><w:r><w:t>a{mark}{mark}b</w:t></w:r><w:r><w:t>c</w:t></w:r></w:p>")
        done = patcher.read_zip_entry(patcher.unmark_writer_spaces(out.getvalue(), mark), "word/document.xml").decode()
        self.assertEqual(done, '<w:p><w:r><w:t xml:space="preserve">a  b</w:t></w:r><w:r><w:t>c</w:t></w:r></w:p>')


if __name__ == "__main__":
    unittest.main()
