"""Đoạn văn có hộp chữ: sửa chữ trong hộp giữ khung gốc; kiểu đoạn được nhận ra dù hộp nằm giữa đoạn."""
import io
import unittest
import zipfile

from adapters.libreoffice.common import ooxml_zip_patch as patcher


def para(text, mark, extra=""):
    return (f'<w:p><w:bookmarkStart w:id="1" w:name="{mark}"/>{extra}<w:r><w:t>{text}</w:t></w:r></w:p>')


def box(text, name, fill="FFF2CC"):
    return (f'<w:r><w:drawing><wp:anchor><wp:positionH relativeFrom="column"/><wp:docPr id="1" name="{name}"/><wps:wsp>'
            f'<wps:spPr><a:srgbClr val="{fill}"/></wps:spPr><wps:txbx><w:txbxContent><w:p><w:r><w:t>{text}</w:t></w:r></w:p>'
            '</w:txbxContent></wps:txbx></wps:wsp></wp:anchor></w:drawing></w:r>')


class TextBoxParagraphTests(unittest.TestCase):
    def test_edited_box_keeps_its_frame_and_paragraph(self):
        original = f"<w:body><w:p><w:r><w:t>Mở đầu</w:t></w:r></w:p><w:p>{box('cũ', 'Hop 1')}<w:r><w:t>Đoạn hai</w:t></w:r></w:p></w:body>"
        gif = '<w:r><w:drawing><wp:anchor><wp:docPr id="2" name="Shape1"/><pic:pic/></wp:anchor></w:drawing></w:r>'
        converted = ("<w:body>" + para("Mở đầu", "vno-untouched-0", gif + box("mới", "Frame1", "FFFFFF"))
                     + para("Đoạn hai", "vno-untouched-2") + "</w:body>")
        html = ('<p id="vno-untouched-0">Mở đầu</p><div data-vno-float-export="textbox" data-vno-source-anchor="0" style="S;">'
                '<p id="vno-edited-1">mới</p></div><p id="vno-untouched-2">Đoạn<img name="Shape1" style="S;"> hai</p>')
        out = patcher._restore_edited_writer_textboxes(converted, original, html)
        first, second = [out[a:b] for a, b in patcher._writer_body_paragraph_ranges(out)]
        self.assertNotIn("wp:anchor", first)
        self.assertEqual(second.count("<wp:anchor"), 1)
        self.assertIn('name="Hop 1"', second)
        self.assertIn("FFF2CC", second)
        self.assertIn("mới", second)
        self.assertNotIn("cũ", second)

    def test_paragraph_style_is_noted_around_a_box(self):
        xml = (f'<w:document><w:body><w:p><w:pPr><w:pStyle w:val="Than"/></w:pPr>{box("hộp", "Hop")}'
               '<w:r><w:t>Đoạn văn</w:t></w:r></w:p></w:body></w:document>')
        data = io.BytesIO()
        with zipfile.ZipFile(data, "w") as archive:
            archive.writestr("word/document.xml", xml)
        html = '<p>Đ<span id="Frame1" style="float:left"><p>hộp</p></span>oạn văn</p>'
        self.assertEqual(
            patcher.inject_docx_run_effects(data.getvalue(), html),
            '<p data-vno-pfx="pst=Than">Đ<span id="Frame1" style="float:left"><p data-vno-pfx="pst=-">hộp</p></span>oạn văn</p>')


if __name__ == "__main__":
    unittest.main()
