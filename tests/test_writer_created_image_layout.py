import unittest
import xml.etree.ElementTree as ET

from adapters.libreoffice.common.ooxml_zip_patch import (
    _writer_repair_float_drawing_namespaces,
    _writer_restore_created_image_layout,
)


def drawing(name: str) -> str:
    return (
        '<wp:inline xmlns:wp="http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing" '
        'xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" '
        'xmlns:pic="http://schemas.openxmlformats.org/drawingml/2006/picture" '
        'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" '
        'distT="0" distB="0" distL="0" distR="0">'
        '<wp:extent cx="533400" cy="304800"/>'
        '<wp:effectExtent l="0" t="0" r="0" b="0"/>'
        f'<wp:docPr id="1" name="{name}"/>'
        '<wp:cNvGraphicFramePr><a:graphicFrameLocks noChangeAspect="1"/></wp:cNvGraphicFramePr>'
        '<a:graphic><a:graphicData><pic:pic/></a:graphicData></a:graphic>'
        '</wp:inline>'
    )


class WriterCreatedImageLayoutTests(unittest.TestCase):
    def test_existing_float_anchor_gets_namespaces_without_payload_change(self):
        xml = (
            '<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">'
            '<w:p><w:r><w:drawing><wp:anchor>'
            '<wp:extent cx="533400" cy="304800"/>'
            '<a:graphic><a:graphicData><pic:pic/></a:graphicData></a:graphic>'
            '</wp:anchor></w:drawing></w:r></w:p></w:document>'
        )
        reference = drawing("inline-reference")

        result = _writer_repair_float_drawing_namespaces(xml, reference)

        ET.fromstring(result)
        self.assertIn('xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main"', result)
        self.assertIn('xmlns:pic="http://schemas.openxmlformats.org/drawingml/2006/picture"', result)
        self.assertIn('<wp:extent cx="533400" cy="304800"/>', result)
        self.assertIn('<a:graphic><a:graphicData><pic:pic/></a:graphicData></a:graphic>', result)

    def test_restored_float_copies_inline_drawing_namespaces_and_is_wellformed(self):
        xml = (
            '<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">'
            f'<w:p><w:r><w:drawing>{drawing("float")}</w:drawing></w:r></w:p>'
            '</w:document>'
        )
        source = '<img src="float.png" data-vno-wrap="square" data-vno-layout-edited="true">'

        result = _writer_restore_created_image_layout(xml, source)

        ET.fromstring(result)
        drawing_start = result.index("<w:drawing")
        drawing_block = result[drawing_start:result.index("</w:drawing>", drawing_start)]
        self.assertIn('xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main"', drawing_block)
        self.assertIn('xmlns:pic="http://schemas.openxmlformats.org/drawingml/2006/picture"', drawing_block)
        self.assertIn('xmlns:wp="http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing"', drawing_block)

    def test_restores_wrap_and_named_page_position(self):
        xml = (
            f"<w:document>{drawing('one')}{drawing('two')}"
            '<w:sectPr><w:pgSz w:w="11906" w:h="16838"/>'
            '<w:pgMar w:left="1701" w:right="850" w:top="1134" w:bottom="1134"/></w:sectPr>'
            "</w:document>"
        )
        source = (
            '<img src="one.png" data-vno-wrap="square" data-vno-layout-edited="true" '
            'data-vno-position="topRight">'
            '<img src="two.png" data-vno-wrap="inline">'
        )

        result = _writer_restore_created_image_layout(xml, source)

        self.assertEqual(result.count("<wp:anchor"), 1)
        self.assertEqual(result.count("<wp:inline"), 1)
        self.assertIn('<wp:positionH relativeFrom="page"><wp:posOffset>6487160</wp:posOffset></wp:positionH>', result)
        self.assertIn('<wp:positionV relativeFrom="page"><wp:posOffset>720090</wp:posOffset></wp:positionV>', result)
        self.assertIn('<wp:wrapSquare wrapText="bothSides"/>', result)
        self.assertIn('behindDoc="0"', result)

    def test_leaves_unedited_imported_image_untouched(self):
        xml = f"<w:document>{drawing('source')}</w:document>"
        source = '<img src="source.png" data-vno-wrap="square">'

        self.assertEqual(_writer_restore_created_image_layout(xml, source), xml)

    def test_maps_top_and_bottom_wrap_without_position(self):
        xml = f"<w:document>{drawing('one')}</w:document>"
        source = '<img src="one.png" data-vno-wrap="topBottom" data-vno-layout-edited="true">'

        result = _writer_restore_created_image_layout(xml, source)

        self.assertIn('<wp:wrapTopAndBottom/>', result)
        self.assertIn('relativeFrom="column"><wp:posOffset>0</wp:posOffset>', result)


if __name__ == "__main__":
    unittest.main()
