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

    def test_text_sharing_a_run_with_the_edited_box_stays(self):
        original = f"<w:body><w:p>{box('cũ', 'Hop 1')}<w:r><w:t>Đoạn đầu</w:t></w:r></w:p></w:body>"
        shared = box("mới", "Frame1", "FFFFFF").replace("</w:drawing></w:r>", "</w:drawing><w:t>Đoạn </w:t></w:r>")
        converted = "<w:body>" + para("đầu", "vno-untouched-1", shared) + "</w:body>"
        html = ('<div data-vno-float-export="textbox" data-vno-source-anchor="0" style="S;"><p id="vno-edited-0">mới</p></div>'
                '<p id="vno-untouched-1">Đoạn đầu</p>')
        out = patcher._restore_edited_writer_textboxes(converted, original, html)
        self.assertEqual(patcher._writer_flow_text(out), "Đoạn đầu")
        self.assertEqual((out.count("mới"), out.count("<w:r>"), out.count("</w:r>")), (1, 4, 4))

    def test_edit_outside_boxes_never_takes_the_box_only_shortcut(self):
        # Từ năm ảnh neo trở lên trong tài liệu ngắn thì có đường tắt trả về tệp gốc.
        boxes = "".join(f'<w:p><w:r><w:drawing><wp:anchor><wp:docPr id="{n + 1}" name="Ảnh {n}"/><pic:pic/></wp:anchor></w:drawing></w:r>'
                        f"<w:r><w:t>Đoạn {n}</w:t></w:r></w:p>" for n in range(5))
        tail = "<w:p><w:r><w:rPr><w:b/></w:rPr><w:t>Số 7.0 </w:t></w:r><w:r><w:t>hết.{}</w:t></w:r></w:p>"

        def package(body):
            data = io.BytesIO()
            with zipfile.ZipFile(data, "w") as archive:
                archive.writestr("word/document.xml", f"<w:document><w:body>{body}</w:body></w:document>")
                archive.writestr("word/_rels/document.xml.rels", "<Relationships></Relationships>")
                archive.writestr("[Content_Types].xml", "<Types></Types>")
            return data.getvalue()

        mark = '<w:p><w:bookmarkStart w:id="9" w:name="vno-edited-9"/>'
        saved = patcher.postprocess_writer_docx(
            package(boxes + tail.format("SỬA").replace("<w:p>", mark, 1)), source_docx=package(boxes + tail.format("SỬA")))
        with zipfile.ZipFile(io.BytesIO(saved)) as archive:
            text = patcher._writer_flow_text(archive.read("word/document.xml").decode())
        self.assertEqual(text.count("Số 7.0"), 1)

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
