"""P14: đoạn lưu từ Writer giữ định dạng nguồn khi mở bằng Word (đo bằng Word COM trên tệp LAN 21/11)."""

from __future__ import annotations

import unittest

from adapters.libreoffice.common.ooxml_zip_patch import (
    _paragraph_plain_text,
    _restore_writer_matched_formatting,
    _writer_restore_created_paragraph_css,
    _writer_restore_edited_paragraph_ppr,
)

W = ('xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main" '
     'xmlns:wp="http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing"')


def _doc(body: str) -> str:
    return f'<w:document {W}><w:body>{body}<w:sectPr/></w:body></w:document>'


LO_PPR = ('<w:pPr><w:pStyle w:val="BodyText"/><w:spacing w:before="0" w:after="283"/>'
          '<w:ind w:hanging="0" w:left="0" w:right="0"/></w:pPr>')


class PlainTextEntityTests(unittest.TestCase):
    def test_quote_entity_and_raw_quote_give_same_key(self):
        raw = '<w:p><w:r><w:t>"V/v: A</w:t></w:r></w:p>'
        escaped = '<w:p><w:r><w:t>&quot;V/v: A</w:t></w:r></w:p>'
        self.assertEqual(_paragraph_plain_text(raw), _paragraph_plain_text(escaped))
        self.assertEqual(_paragraph_plain_text(escaped), '"V/v: A')

    def test_untouched_paragraph_with_quotes_gets_source_spacing_back(self):
        source = _doc('<w:p><w:pPr><w:jc w:val="center"/></w:pPr><w:r><w:t>"Hợp đồng" số 1</w:t></w:r></w:p>')
        converted = _doc(
            f'<w:p>{LO_PPR}<w:bookmarkStart w:id="1" w:name="vno-untouched-0"/><w:bookmarkEnd w:id="1"/>'
            '<w:r><w:t>&quot;Hợp đồng&quot; số 1</w:t></w:r></w:p>'
        )
        restored = _restore_writer_matched_formatting(converted, source)
        self.assertNotIn('w:after="283"', restored)
        self.assertNotIn("BodyText", restored)
        self.assertIn('<w:jc w:val="center"/>', restored)


class CreatedCssPassTests(unittest.TestCase):
    XML = _doc('<w:p><w:pPr><w:ind w:left="990"/></w:pPr><w:r><w:t>Danh sách cổ đông</w:t></w:r></w:p>')

    # Nguồn và bản đã khôi phục cùng pPr (bước khôi phục đoạn chưa sửa đã chạy).
    SOURCE = XML

    def test_untouched_paragraph_css_does_not_override_source_ppr(self):
        html = ('<p data-vno-untouched="1" id="vno-untouched-0" style="margin-left: 1.75cm; margin-top: 0cm; '
                'margin-bottom: 0cm">Danh sách cổ đông</p>')
        self.assertEqual(_writer_restore_created_paragraph_css(self.XML, html, self.SOURCE), self.XML)

    def test_text_only_edit_css_does_not_override_source_ppr(self):
        html = ('<p data-vno-edited="1" data-vno-ppr-same="1" id="vno-edited-0" style="margin-left: 1.75cm">'
                'Danh sách cổ đông</p>')
        self.assertEqual(_writer_restore_created_paragraph_css(self.XML, html, self.SOURCE), self.XML)

    def test_untouched_paragraph_not_restored_still_gets_css(self):
        # Bước khôi phục không ghép được đoạn (pPr khác nguồn): giữ cách cũ, áp CSS.
        source = self.XML.replace('<w:ind w:left="990"/>', '<w:ind w:left="990"/><w:spacing w:after="160"/>')
        html = ('<p data-vno-untouched="1" id="vno-untouched-0" style="margin-bottom: 0.28cm">'
                'Danh sách cổ đông</p>')
        patched = _writer_restore_created_paragraph_css(self.XML, html, source)
        self.assertIn('w:after="160"', patched)

    def test_paragraph_formatting_edit_still_applies_css(self):
        html = '<p data-vno-edited="1" id="vno-edited-0" style="margin-left: 1.75cm">Danh sách cổ đông</p>'
        patched = _writer_restore_created_paragraph_css(self.XML, html, self.SOURCE)
        self.assertIn('w:left="992"', patched)


class EditedParagraphPprTests(unittest.TestCase):
    SOURCE = _doc(
        '<w:p><w:pPr><w:pStyle w:val="Title"/><w:jc w:val="center"/></w:pPr><w:r><w:t>SERVICE CONTRACT</w:t></w:r></w:p>'
        '<w:p><w:r><w:t>Điều 1</w:t></w:r></w:p>'
    )

    def _converted(self) -> str:
        return _doc(
            f'<w:p>{LO_PPR}<w:bookmarkStart w:id="7" w:name="vno-edited-0"/><w:bookmarkEnd w:id="7"/>'
            '<w:r><w:rPr><w:b/></w:rPr><w:t>SERVICE CONTRACT ZQ</w:t></w:r></w:p>'
            '<w:p><w:r><w:t>Điều 1</w:t></w:r></w:p>'
        )

    def test_text_only_edit_restores_source_paragraph_properties(self):
        html = '<p id="vno-edited-0" data-vno-edited="1" data-vno-ppr-same="1">SERVICE CONTRACT ZQ</p>'
        restored = _writer_restore_edited_paragraph_ppr(self._converted(), self.SOURCE, html)
        self.assertIn('<w:pStyle w:val="Title"/>', restored)
        self.assertNotIn('w:after="283"', restored)
        self.assertIn("SERVICE CONTRACT ZQ", restored)
        self.assertIn("<w:b/>", restored)  # run của bản chuyển đổi (người dùng có thể đã đổi) giữ nguyên

    def test_marker_with_inner_anchor_is_recognised(self):
        html = ('<p id="keep" data-vno-edited="1" data-vno-ppr-same="1"><a name="vno-edited-0"></a>'
                'SERVICE CONTRACT ZQ</p>')
        restored = _writer_restore_edited_paragraph_ppr(self._converted(), self.SOURCE, html)
        self.assertIn('<w:pStyle w:val="Title"/>', restored)

    def test_paragraph_level_edit_keeps_converted_properties(self):
        html = '<p id="vno-edited-0" data-vno-edited="1" style="text-align:right">SERVICE CONTRACT ZQ</p>'
        converted = self._converted()
        self.assertEqual(_writer_restore_edited_paragraph_ppr(converted, self.SOURCE, html), converted)

    def test_table_cell_keeps_converted_ppr_when_table_style_was_not_restored(self):
        # d13: ô bảng nguồn kế thừa giãn dòng của kiểu bảng TableGrid; bản lưu mất tblStyle → giữ pPr LibreOffice.
        source = _doc('<w:tbl><w:tblPr><w:tblStyle w:val="TableGrid"/></w:tblPr><w:tr><w:tc>'
                      '<w:p><w:pPr><w:spacing w:after="0"/></w:pPr><w:r><w:t>Hạng mục</w:t></w:r></w:p>'
                      '</w:tc></w:tr></w:tbl>')
        cell = ('<w:p><w:pPr><w:spacing w:lineRule="auto" w:line="240" w:before="0" w:after="0"/></w:pPr>'
                '<w:bookmarkStart w:id="1" w:name="vno-edited-0"/><w:bookmarkEnd w:id="1"/>'
                '<w:r><w:t>Hạng mục ZQ</w:t></w:r></w:p>')
        html = '<p id="vno-edited-0" data-vno-ppr-same="1">Hạng mục ZQ</p>'
        lost_style = _doc(f'<w:tbl><w:tblPr><w:tblW w:w="100" w:type="dxa"/></w:tblPr><w:tr><w:tc>{cell}</w:tc></w:tr></w:tbl>')
        self.assertEqual(_writer_restore_edited_paragraph_ppr(lost_style, source, html), lost_style)
        kept_style = lost_style.replace('<w:tblW w:w="100" w:type="dxa"/>', '<w:tblStyle w:val="TableGrid"/>')
        self.assertNotIn('w:line="240"', _writer_restore_edited_paragraph_ppr(kept_style, source, html))

    def test_rewritten_text_is_not_paired(self):
        html = '<p id="vno-edited-0" data-vno-ppr-same="1">x</p>'
        converted = self._converted().replace("SERVICE CONTRACT ZQ", "Một nội dung hoàn toàn khác hẳn")
        self.assertEqual(_writer_restore_edited_paragraph_ppr(converted, self.SOURCE, html), converted)


class TableCellPictureCarrierTests(unittest.TestCase):
    @staticmethod
    def _anchor(name: str) -> str:
        return (f'<w:r><w:drawing><wp:anchor distT="0" distB="0"><wp:extent cx="10" cy="10"/>'
                f'<wp:docPr id="3" name="{name}"/></wp:anchor></w:drawing></w:r>')

    def _table(self, cell_ppr: str, marker: str = "") -> str:
        return (
            f'<w:tbl><w:tr><w:tc><w:p>{marker}<w:r><w:t>Ảnh sản phẩm</w:t></w:r></w:p>'
            f'<w:p>{cell_ppr}{self._anchor("Picture 3")}</w:p>'
            f'<w:p><w:r><w:t>Giá bán</w:t></w:r></w:p></w:tc></w:tr></w:tbl>'
        )

    def test_picture_carrier_in_table_cell_gets_source_ppr(self):
        source = _doc(self._table('<w:pPr><w:jc w:val="center"/></w:pPr>'))
        converted = _doc(self._table(
            '<w:pPr><w:pStyle w:val="TableContents"/><w:spacing w:before="0" w:after="283"/><w:jc w:val="center"/></w:pPr>'))
        restored = _restore_writer_matched_formatting(converted, source)
        self.assertNotIn("TableContents", restored)
        self.assertNotIn('w:after="283"', restored)
        self.assertIn('name="Picture 3"', restored)

    def test_duplicate_picture_names_are_not_trusted(self):
        source = _doc(self._table('<w:pPr><w:jc w:val="center"/></w:pPr>') + f'<w:p>{self._anchor("Picture 3")}</w:p>')
        converted_table = self._table(
            '<w:pPr><w:pStyle w:val="TableContents"/><w:spacing w:before="0" w:after="283"/></w:pPr>')
        converted = _doc(converted_table + f'<w:p>{self._anchor("Picture 3")}</w:p>')
        restored = _restore_writer_matched_formatting(converted, source)
        self.assertIn("TableContents", restored)


if __name__ == "__main__":
    unittest.main()
