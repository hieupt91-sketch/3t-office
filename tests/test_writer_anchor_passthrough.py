from __future__ import annotations

import importlib.util
import io
import json
import re
import zipfile
from pathlib import Path
import unittest


ROOT = Path(__file__).resolve().parents[1]
PATCHER = ROOT / "adapters" / "libreoffice" / "common" / "ooxml_zip_patch.py"
spec = importlib.util.spec_from_file_location("writer_anchor_patcher", PATCHER)
patcher = importlib.util.module_from_spec(spec)
spec.loader.exec_module(patcher)

IMAGE_REL = "http://schemas.openxmlformats.org/officeDocument/2006/relationships/image"


def make_docx(document_body: str, rels: str = "", media: dict[str, bytes] | None = None) -> bytes:
    document = (
        '<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main" '
        'xmlns:wp="http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing" '
        'xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" '
        'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" '
        'xmlns:pic="http://schemas.openxmlformats.org/drawingml/2006/picture" '
        'xmlns:wpg="http://schemas.microsoft.com/office/word/2010/wordprocessingGroup">'
        f'<w:body>{document_body}</w:body></w:document>'
    )
    content_types = (
        '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
        '<Default Extension="xml" ContentType="application/xml"/></Types>'
    )
    relationships = (
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        f'{rels}</Relationships>'
    )
    result = io.BytesIO()
    with zipfile.ZipFile(result, "w", zipfile.ZIP_DEFLATED) as archive:
        archive.writestr("[Content_Types].xml", content_types)
        archive.writestr("word/document.xml", document)
        archive.writestr("word/_rels/document.xml.rels", relationships)
        for name, payload in (media or {}).items():
            archive.writestr(name, payload)
    return result.getvalue()


def anchor(name: str, payload: str, rid: str = "rId7", docpr_id: int = 1) -> str:
    return (
        '<w:p><w:r><w:drawing><wp:anchor behindDoc="1">'
        '<wp:positionH relativeFrom="page"><wp:posOffset>-800100</wp:posOffset></wp:positionH>'
        '<wp:positionV relativeFrom="page"><wp:posOffset>-914400</wp:posOffset></wp:positionV>'
        '<wp:wrapTopAndBottom/><wp:docPr '
        f'id="{docpr_id}" name="{name}"/>{payload}<a:blip r:embed="{rid}"/>'
        '</wp:anchor></w:drawing></w:r></w:p>'
    )


class WriterAnchorPassthroughTests(unittest.TestCase):
    def test_relocate_empty_anchors_by_equal_paragraph_gap_when_bookmarks_collapse(self):
        first = '<wp:anchor><wp:docPr id="1" name="Rectangle A"/><wps:wsp/></wp:anchor>'
        second = '<wp:anchor><wp:docPr id="2" name="Rectangle B"/><wps:wsp/></wp:anchor>'
        tail = ''.join(f'<w:p><w:r><w:t>Tail {index}</w:t></w:r></w:p>' for index in range(30))
        source_xml = (
            '<w:document><w:body>'
            '<w:p><w:r><w:t>Top</w:t></w:r></w:p>'
            f'<w:p><w:pPr><w:pStyle w:val="ListParagraph"/></w:pPr><w:r><w:drawing>{first}</w:drawing></w:r></w:p>'
            f'<w:p><w:pPr><w:pStyle w:val="ListParagraph"/></w:pPr><w:r><w:drawing>{second}</w:drawing></w:r></w:p>'
            '<w:p/><w:p><w:r><w:t>Stable boundary</w:t></w:r></w:p>'
            f'{tail}</w:body></w:document>'
        )
        converted_xml = (
            '<w:document><w:body>'
            '<w:p><w:bookmarkStart w:id="1" w:name="vno-untouched-0"/>'
            '<w:r><w:t>Top</w:t></w:r>'
            f'<w:r><w:drawing>{first}</w:drawing></w:r>'
            f'<w:r><w:drawing>{second}</w:drawing></w:r></w:p>'
            '<w:p><w:bookmarkStart w:id="2" w:name="vno-untouched-1"/>'
            '<w:pPr><w:pStyle w:val="BodyText"/></w:pPr></w:p>'
            '<w:p><w:bookmarkStart w:id="3" w:name="vno-untouched-2"/></w:p>'
            '<w:p/><w:p><w:bookmarkStart w:id="3" w:name="vno-untouched-4"/>'
            '<w:r><w:t>Stable boundary</w:t></w:r></w:p>'
            f'{tail}</w:body></w:document>'
        )

        result = patcher._relocate_passthrough_anchors(converted_xml, source_xml)
        result = patcher._restore_writer_matched_formatting(result, source_xml)
        paragraphs = re.findall(r'<w:p\b[^>]*>[\s\S]*?</w:p>', result)
        self.assertIn('name="Rectangle A"', paragraphs[1])
        self.assertIn('name="Rectangle B"', paragraphs[2])
        self.assertIn('w:val="ListParagraph"', paragraphs[1])
        self.assertIn('w:val="ListParagraph"', paragraphs[2])
        self.assertNotIn('name="Rectangle A"', paragraphs[0])
        self.assertNotIn('name="Rectangle B"', paragraphs[0])

    def test_missing_drawing_uses_matching_empty_untouched_paragraph_after_extra_flow_para(self):
        shape = (
            '<wp:anchor><wp:docPr id="7" name="Rectangle 7"/>'
            '<wps:wsp><a:prstGeom prst="rect"/></wps:wsp></wp:anchor>'
        )
        source_xml = (
            '<w:document><w:body>'
            '<w:p><w:r><w:t>Before</w:t></w:r></w:p>'
            f'<w:p><w:r><w:drawing>{shape}</w:drawing></w:r></w:p>'
            '<w:p><w:r><w:t>After</w:t></w:r></w:p></w:body></w:document>'
        )
        converted_xml = (
            '<w:document><w:body>'
            '<w:p><w:bookmarkStart w:id="1" w:name="vno-untouched-0"/>'
            '<w:r><w:t>Before</w:t></w:r></w:p>'
            '<w:p><w:r><w:t>LibreOffice spacer</w:t></w:r></w:p>'
            '<w:p><w:bookmarkStart w:id="2" w:name="vno-untouched-1"/></w:p>'
            '<w:p><w:bookmarkStart w:id="3" w:name="vno-untouched-2"/>'
            '<w:r><w:t>After</w:t></w:r></w:p></w:body></w:document>'
        )

        result = patcher._restore_missing_writer_drawings(converted_xml, source_xml, set())
        paragraphs = re.findall(r'<w:p\b[^>]*>[\s\S]*?</w:p>', result)
        carrier = next(paragraph for paragraph in paragraphs if 'name="Rectangle 7"' in paragraph)
        self.assertIn('w:name="vno-untouched-1"', carrier)
        self.assertNotIn("LibreOffice spacer", carrier)

    def test_group_anchor_xml_media_relationship_and_content_type_are_preserved(self):
        source_anchor = anchor("Group 7068", '<wpg:wgp><a:graphic><a:t>CATALOG</a:t></a:graphic></wpg:wgp>')
        source = make_docx(
            source_anchor,
            f'<Relationship Id="rId7" Type="{IMAGE_REL}" Target="media/cover.png"/>',
            {"word/media/cover.png": b"purple-cover"},
        )
        converted = make_docx(
            anchor("Group 7068", '<pic:pic><a:t>rasterized</a:t></pic:pic>', "rId2", 1),
            f'<Relationship Id="rId2" Type="{IMAGE_REL}" Target="media/blue.png"/>',
            {"word/media/blue.png": b"blue-cover"},
        )

        result = patcher.postprocess_writer_docx(converted, source_docx=source)
        with zipfile.ZipFile(io.BytesIO(result)) as archive:
            xml = archive.read("word/document.xml").decode()
            rels = archive.read("word/_rels/document.xml.rels").decode()
            content_types = archive.read("[Content_Types].xml").decode()
            names = set(archive.namelist())
            copied_name = re.search(r'Target="(media/vno_passthrough_[^"]+\.png)"', rels).group(1)
            self.assertEqual(archive.read("word/" + copied_name), b"purple-cover")
        self.assertIn("<wpg:wgp>", xml)
        self.assertIn("CATALOG", xml)
        self.assertNotIn("rasterized", xml)
        self.assertNotIn('Id="rId2"', rels)
        self.assertNotIn("word/media/blue.png", names)
        self.assertRegex(xml, r'r:embed="rId\d+"')
        self.assertIn('Extension="png" ContentType="image/png"', content_types)

    def test_same_paragraph_fallback_does_not_replace_later_unmatched_anchor(self):
        source = make_docx(anchor("Original group", "<wpg:wgp/>", docpr_id=9))
        converted = make_docx(
            anchor("Generated A", "<pic:pic/>", docpr_id=1)
            + anchor("Generated B", "<pic:pic/>", docpr_id=2)
        )
        result = patcher.postprocess_writer_docx(converted, source_docx=source)
        xml = zipfile.ZipFile(io.BytesIO(result)).read("word/document.xml").decode()
        self.assertIn("Original group", xml)
        self.assertIn("Generated B", xml)

    def test_untouched_starwriter_frame_restores_native_textbox_and_drops_shape_gifs(self):
        source_rect = (
            '<w:p><w:r><w:drawing><wp:anchor>'
            '<wp:docPr id="1" name="Rectangle 2"/>'
            '<wps:wsp><wps:cNvPr name="Rectangle 2"/><wps:spPr>'
            '<a:solidFill><a:srgbClr val="1F4E79"/></a:solidFill></wps:spPr>'
            '<wps:txbx><w:txbxContent><w:p><w:r><w:t>BAN GIAM DOC</w:t></w:r></w:p>'
            '</w:txbxContent></wps:txbx></wps:wsp></wp:anchor></w:drawing></w:r></w:p>'
        )
        source_line = (
            '<w:p><w:r><w:drawing><wp:anchor>'
            '<wp:docPr id="2" name="Elbow Connector 23"/>'
            '<wps:wsp><wps:cNvPr name="Elbow Connector 23"/></wps:wsp>'
            '</wp:anchor></w:drawing></w:r></w:p>'
        )
        source = make_docx(source_rect + source_line)
        converted = make_docx(
            '<w:p><w:bookmarkStart w:id="1" w:name="vno-untouched-0"/>'
            '<w:r><w:drawing><wp:anchor><wp:docPr id="10" name="Shape1"/>'
            '<pic:pic><a:blip r:embed="rId2"/></pic:pic></wp:anchor></w:drawing></w:r></w:p>'
            '<w:p><w:r><w:drawing><wp:anchor><wp:docPr id="11" name="Shape2"/>'
            '<pic:pic><a:blip r:embed="rId3"/></pic:pic></wp:anchor></w:drawing></w:r></w:p>'
            '<w:p><w:r><w:drawing><wp:anchor><wp:docPr id="12" name="Frame1"/>'
            '<wps:txbx/><w:txbxContent><w:p><w:r><w:t>BAN GIAM DOC</w:t></w:r></w:p>'
            '</w:txbxContent></wp:anchor></w:drawing></w:r></w:p>',
            f'<Relationship Id="rId2" Type="{IMAGE_REL}" Target="media/image2.gif"/>'
            f'<Relationship Id="rId3" Type="{IMAGE_REL}" Target="media/image3.gif"/>',
            {"word/media/image2.gif": b"GIF89a-rect", "word/media/image3.gif": b"GIF89a-line"},
        )
        result = patcher.postprocess_writer_docx(converted, source_docx=source)
        with zipfile.ZipFile(io.BytesIO(result)) as archive:
            xml = archive.read("word/document.xml").decode()
            names = set(archive.namelist())
        self.assertEqual(len(re.findall(r"<wp:anchor\b", xml)), 2)
        self.assertEqual(len(re.findall(r"<pic:pic\b", xml)), 0)
        self.assertIn('name="Rectangle 2"', xml)
        self.assertIn('name="Elbow Connector 23"', xml)
        self.assertIn("BAN GIAM DOC", xml)
        self.assertIn('val="1F4E79"', xml)
        self.assertNotIn("Frame1", xml)
        self.assertNotIn("Shape1", xml)
        self.assertNotIn("Shape2", xml)
        self.assertFalse(any(name.endswith(".gif") for name in names))

    def test_starwriter_gif_is_kept_when_textbox_was_edited(self):
        source = make_docx(
            '<w:p><w:r><w:drawing><wp:anchor>'
            '<wp:docPr id="1" name="Rectangle 2"/>'
            '<wps:wsp><wps:txbx><w:txbxContent><w:p><w:r><w:t>BAN GIAM DOC</w:t></w:r></w:p>'
            '</w:txbxContent></wps:txbx></wps:wsp></wp:anchor></w:drawing></w:r></w:p>'
        )
        converted = make_docx(
            '<w:p><w:r><w:drawing><wp:anchor><wp:docPr id="10" name="Shape1"/>'
            '<pic:pic><a:blip r:embed="rId2"/></pic:pic></wp:anchor></w:drawing></w:r></w:p>'
            '<w:p><w:r><w:drawing><wp:anchor><wp:docPr id="12" name="Frame1"/>'
            '<wps:txbx/><w:txbxContent><w:p><w:bookmarkStart w:id="1" w:name="vno-edited-0"/>'
            '<w:r><w:t>ZZ BAN GIAM DOC</w:t></w:r></w:p></w:txbxContent></wp:anchor></w:drawing></w:r></w:p>',
            f'<Relationship Id="rId2" Type="{IMAGE_REL}" Target="media/image2.gif"/>',
            {"word/media/image2.gif": b"GIF89a-rect"},
        )
        result = patcher.postprocess_writer_docx(converted, source_docx=source)
        with zipfile.ZipFile(io.BytesIO(result)) as archive:
            xml = archive.read("word/document.xml").decode()
            names = set(archive.namelist())
        self.assertIn("Frame1", xml)
        self.assertIn("ZZ BAN GIAM DOC", xml)
        self.assertIn("Shape1", xml)
        self.assertTrue(any(name.endswith(".gif") for name in names))

    def test_named_png_picture_is_not_dropped_as_starwriter_gif(self):
        source = make_docx(
            '<w:p><w:r><w:drawing><wp:anchor><wp:docPr id="1" name="Picture 4"/>'
            '<pic:pic><a:blip r:embed="rId7"/></pic:pic></wp:anchor></w:drawing></w:r></w:p>',
            f'<Relationship Id="rId7" Type="{IMAGE_REL}" Target="media/cover.png"/>',
            {"word/media/cover.png": b"png-bytes"},
        )
        converted = make_docx(
            '<w:p><w:bookmarkStart w:id="1" w:name="vno-untouched-0"/>'
            '<w:r><w:drawing><wp:anchor><wp:docPr id="1" name="Picture 4"/>'
            '<pic:pic><a:blip r:embed="rId2"/></pic:pic></wp:anchor></w:drawing></w:r></w:p>',
            f'<Relationship Id="rId2" Type="{IMAGE_REL}" Target="media/cover.png"/>',
            {"word/media/cover.png": b"png-bytes"},
        )
        result = patcher.postprocess_writer_docx(converted, source_docx=source)
        xml = zipfile.ZipFile(io.BytesIO(result)).read("word/document.xml").decode()
        self.assertIn("Picture 4", xml)
        self.assertIn("<pic:pic", xml)

    def test_standalone_callout_with_group_label_is_kept(self):
        source_xml = (
            '<w:p><w:r><w:drawing><wp:anchor><wp:docPr id="1" name="Group 368"/>'
            '<wpg:wgp><wps:txbx><w:txbxContent><w:p><w:r><w:t>Camera ong khoi</w:t></w:r></w:p>'
            '</w:txbxContent></wps:txbx></wpg:wgp></wp:anchor></w:drawing></w:r></w:p>'
            '<w:p><w:r><w:drawing><wp:anchor><wp:docPr id="14" name="Rectangle 14"/>'
            '<wps:wsp><wps:txbx><w:txbxContent><w:p><w:r><w:t>Camera ong khoi</w:t></w:r></w:p>'
            '</w:txbxContent></wps:txbx></wps:wsp></wp:anchor></w:drawing></w:r></w:p>'
        )
        converted_xml = (
            '<w:p><w:r><w:drawing><wp:anchor><wp:docPr id="2" name="Frame1"/>'
            '<wps:txbx/><w:txbxContent><w:p><w:r><w:t>Camera ong khoi</w:t></w:r></w:p>'
            '</w:txbxContent></wp:anchor></w:drawing></w:r></w:p>'
            '<w:p><w:r><w:drawing><wp:anchor><wp:docPr id="3" name="Frame2"/>'
            '<wps:txbx/><w:txbxContent><w:p><w:r><w:t>Camera ong khoi</w:t></w:r></w:p>'
            '</w:txbxContent></wp:anchor></w:drawing></w:r></w:p>'
        )
        source = make_docx(source_xml)
        converted = make_docx(converted_xml)
        kept = patcher._remove_duplicate_writer_textbox_anchors(converted_xml, source_xml)
        self.assertEqual(len(re.findall(r"<wp:anchor\b", kept)), 1)
        result = patcher.postprocess_writer_docx(converted, source_docx=source)
        xml = zipfile.ZipFile(io.BytesIO(result)).read("word/document.xml").decode()
        self.assertIn('name="Rectangle 14"', xml)
        self.assertIn('name="Group 368"', xml)
        self.assertEqual(len(re.findall(r"<wp:anchor\b", xml)), 2)
        self.assertNotIn("Frame1", xml)
        self.assertNotIn("Frame2", xml)

    def test_group_flow_text_present_in_source_is_not_removed(self):
        source_xml = (
            '<w:body>'
            '<w:p><w:r><w:drawing><wp:anchor><wp:docPr id="1" name="Group 1"/>'
            '<wpg:wgp><wps:wsp><wps:txbx><w:txbxContent>'
            '<w:p><w:r><w:t>Trạm SS04 tủ CEM-DAS</w:t></w:r></w:p>'
            '</w:txbxContent></wps:txbx></wps:wsp></wpg:wgp>'
            '</wp:anchor></w:drawing></w:r></w:p>'
            '<w:p><w:r><w:t>Trạm SS04 tủ CEM-DAS</w:t></w:r></w:p>'
            '</w:body>'
        )
        converted_xml = (
            '<w:body>'
            '<w:p><w:bookmarkStart w:id="1" w:name="vno-untouched-0"/>'
            '<w:r><w:t>Trạm SS04 tủ CEM-DAS</w:t></w:r></w:p>'
            '</w:body>'
        )

        kept = patcher._remove_duplicate_writer_group_flow_paragraphs(
            converted_xml, source_xml,
        )

        self.assertIn("Trạm SS04 tủ CEM-DAS", kept)

    def test_empty_textbox_frame_restores_source_name(self):
        source = make_docx(
            '<w:p><w:r><w:drawing><wp:anchor><wp:docPr id="44" name="Rectangle 44"/>'
            '<wps:wsp><wps:txbx><w:txbxContent><w:p><w:r><w:t></w:t></w:r></w:p>'
            '</w:txbxContent></wps:txbx></wps:wsp></wp:anchor></w:drawing></w:r></w:p>'
        )
        converted = make_docx(
            '<w:p><w:bookmarkStart w:id="1" w:name="vno-untouched-0"/>'
            '<w:r><w:drawing><wp:anchor><wp:docPr id="6" name="Frame6"/>'
            '<wps:txbx/><w:txbxContent><w:p><w:r><w:t></w:t></w:r></w:p>'
            '</w:txbxContent></wp:anchor></w:drawing></w:r></w:p>'
        )
        result = patcher.postprocess_writer_docx(converted, source_docx=source)
        xml = zipfile.ZipFile(io.BytesIO(result)).read("word/document.xml").decode()
        self.assertIn('name="Rectangle 44"', xml)
        self.assertNotIn("Frame6", xml)
        self.assertEqual(len(re.findall(r"<wps:wsp\b", xml)), 1)

    def test_missing_connector_is_inserted_without_doubling(self):
        source = make_docx(
            '<w:p><w:r><w:t>Before the line</w:t></w:r></w:p>'
            '<w:p><w:r><w:drawing><wp:anchor><wp:docPr id="1" name="Straight Connector 1"/>'
            '<wps:wsp><a:prstGeom prst="line"><a:avLst/></a:prstGeom></wps:wsp>'
            '</wp:anchor></w:drawing></w:r></w:p>'
            '<w:p><w:r><w:t>After the line</w:t></w:r></w:p>'
        )
        converted = make_docx(
            '<w:p><w:bookmarkStart w:id="1" w:name="vno-untouched-0"/>'
            '<w:r><w:t>Before the line</w:t></w:r></w:p>'
            '<w:p><w:bookmarkStart w:id="2" w:name="vno-untouched-1"/>'
            '<w:r><w:t>After the line</w:t></w:r></w:p>'
        )
        result = patcher.postprocess_writer_docx(converted, source_docx=source)
        xml = zipfile.ZipFile(io.BytesIO(result)).read("word/document.xml").decode()
        self.assertEqual(len(re.findall(r'name="Straight Connector 1"', xml)), 1)
        self.assertEqual(len(re.findall(r"<wps:wsp\b", xml)), 1)
        self.assertEqual(len(re.findall(r"<wp:anchor\b", xml)), 1)
        self.assertLess(xml.find("Before the line"), xml.find("Straight Connector 1"))
        self.assertLess(xml.find("Straight Connector 1"), xml.find("After the line"))

    def test_inline_group_without_anchor_is_inserted(self):
        source = make_docx(
            '<w:p><w:r><w:t>Caption</w:t></w:r></w:p>'
            '<w:p><w:r><w:drawing><wp:inline><wp:docPr id="1893" name="Group 1893"/>'
            '<wpg:wgp><wps:wsp><wps:cNvPr name="Shape 2327"/>'
            '<a:custGeom><a:pathLst/></a:custGeom></wps:wsp></wpg:wgp>'
            '</wp:inline></w:drawing></w:r></w:p>'
        )
        converted = make_docx(
            '<w:p><w:bookmarkStart w:id="1" w:name="vno-untouched-0"/>'
            '<w:r><w:t>Caption</w:t></w:r></w:p>'
        )
        result = patcher.postprocess_writer_docx(converted, source_docx=source)
        xml = zipfile.ZipFile(io.BytesIO(result)).read("word/document.xml").decode()
        self.assertIn('name="Group 1893"', xml)
        self.assertIn("<wpg:wgp>", xml)
        self.assertEqual(len(re.findall(r"<wps:wsp\b", xml)), 1)
        self.assertEqual(len(re.findall(r"<wp:inline\b", xml)), 1)
        self.assertEqual(len(re.findall(r'name="Group 1893"', xml)), 1)

    def test_connector_in_empty_paragraph_goes_into_matching_empty_paragraph(self):
        # d06: connectors sit in empty paragraphs the text LCS cannot pair. Adding a new
        # paragraph for them pushed the saved document from 3 to 4 pages.
        source = make_docx(
            '<w:p><w:r><w:t>Before the line</w:t></w:r></w:p>'
            '<w:p><w:r><w:drawing><wp:anchor><wp:docPr id="1" name="Straight Connector 1"/>'
            '<wps:wsp><a:prstGeom prst="line"><a:avLst/></a:prstGeom></wps:wsp>'
            '</wp:anchor></w:drawing></w:r></w:p>'
            '<w:p><w:r><w:t>After the line</w:t></w:r></w:p>'
        )
        converted = make_docx(
            '<w:p><w:bookmarkStart w:id="1" w:name="vno-untouched-0"/>'
            '<w:r><w:t>Before the line</w:t></w:r></w:p>'
            '<w:p/>'
            '<w:p><w:bookmarkStart w:id="2" w:name="vno-untouched-1"/>'
            '<w:r><w:t>After the line</w:t></w:r></w:p>'
        )
        result = patcher.postprocess_writer_docx(converted, source_docx=source)
        xml = zipfile.ZipFile(io.BytesIO(result)).read("word/document.xml").decode()
        body = xml[xml.find("<w:body>"):xml.find("</w:body>")]
        self.assertEqual(len(re.findall(r"<w:p[ >/]", body)), 3)
        self.assertEqual(len(re.findall(r'name="Straight Connector 1"', xml)), 1)
        self.assertLess(xml.find("Before the line"), xml.find("Straight Connector 1"))
        self.assertLess(xml.find("Straight Connector 1"), xml.find("After the line"))

    def test_restored_drawing_ids_do_not_collide_with_converted_ids(self):
        # d06: restored "Rectangle 105" kept source id 105 while LibreOffice had already
        # numbered "Rectangle 87" 105; Word then reported the package as corrupted.
        source = make_docx(
            '<w:p><w:r><w:t>Chart title</w:t></w:r></w:p>'
            '<w:p><w:r><w:t>Line holder</w:t>'
            '<w:drawing><wp:anchor><wp:docPr id="105" name="Straight Connector 105"/>'
            '<wps:wsp><a:prstGeom prst="line"><a:avLst/></a:prstGeom></wps:wsp>'
            '</wp:anchor></w:drawing></w:r></w:p>'
        )
        converted = make_docx(
            '<w:p><w:bookmarkStart w:id="1" w:name="vno-untouched-0"/>'
            '<w:r><w:t>Chart title</w:t></w:r>'
            '<w:r><w:drawing><wp:inline><wp:docPr id="105" name="Picture 1"/>'
            '<a:graphic/></wp:inline></w:drawing></w:r></w:p>'
            '<w:p><w:bookmarkStart w:id="2" w:name="vno-untouched-1"/>'
            '<w:r><w:t>Line holder</w:t></w:r></w:p>'
        )
        result = patcher.postprocess_writer_docx(converted, source_docx=source)
        xml = zipfile.ZipFile(io.BytesIO(result)).read("word/document.xml").decode()
        ids = re.findall(r'<wp:docPr\b[^>]*\bid="(\d+)"', xml)
        self.assertIn('name="Straight Connector 105"', xml)
        self.assertEqual(len(ids), len(set(ids)), ids)

    def test_unique_docpr_ids_renumbers_only_repeats(self):
        xml = ('<wp:docPr id="5" name="A"/><wp:docPr id="7" name="B"/>'
               '<wp:docPr id="5" name="C"/><wp:docPr id="8" name="D"/>')
        fixed = patcher._writer_unique_docpr_ids(xml)
        self.assertEqual(re.findall(r'id="(\d+)" name="(\w)"', fixed),
                         [("5", "A"), ("7", "B"), ("9", "C"), ("8", "D")])
        self.assertEqual(patcher._writer_unique_docpr_ids(fixed), fixed)

    def test_untouched_textbox_anchor_returns_to_its_source_paragraph(self):
        # d06: LibreOffice emits text-box Frames at the start of the body; after passthrough
        # they carry the source name but stayed in paragraph 0 (Word showed page-3 callouts
        # on page 1).
        textbox = ('<wp:anchor><wp:docPr id="14" name="Rectangle 14"/>'
                   '<wps:wsp><wps:txbx><w:txbxContent><w:p><w:r><w:t>Camera</w:t></w:r></w:p>'
                   '</w:txbxContent></wps:txbx></wps:wsp></wp:anchor>')
        source = make_docx(
            '<w:p><w:r><w:t>Title</w:t></w:r></w:p>'
            '<w:p><w:r><w:t>Middle</w:t></w:r></w:p>'
            f'<w:p><w:r><w:t>Callout holder</w:t></w:r><w:r><w:drawing>{textbox}</w:drawing></w:r></w:p>'
        )
        converted = make_docx(
            '<w:p><w:bookmarkStart w:id="1" w:name="vno-untouched-0"/>'
            f'<w:r><w:t>Title</w:t></w:r><w:r><w:drawing>{textbox}</w:drawing></w:r></w:p>'
            '<w:p><w:bookmarkStart w:id="2" w:name="vno-untouched-1"/><w:r><w:t>Middle</w:t></w:r></w:p>'
            '<w:p><w:bookmarkStart w:id="3" w:name="vno-untouched-2"/><w:r><w:t>Callout holder</w:t></w:r></w:p>'
        )
        result = patcher.postprocess_writer_docx(converted, source_docx=source)
        xml = zipfile.ZipFile(io.BytesIO(result)).read("word/document.xml").decode()
        self.assertEqual(len(re.findall(r'name="Rectangle 14"', xml)), 1)
        self.assertLess(xml.find("Callout holder"), xml.find('name="Rectangle 14"'))

    def test_group_follows_exact_text_match_without_untouched_bookmark(self):
        # d06: the paragraph holding Group 368 matched by text but had lost its
        # vno-untouched bookmark, so the group was left in paragraph 0.
        group = ('<wp:anchor><wp:docPr id="368" name="Group 368"/>'
                 '<wpg:wgp><wps:wsp><a:prstGeom prst="rect"><a:avLst/></a:prstGeom></wps:wsp></wpg:wgp>'
                 '</wp:anchor>')
        source = make_docx(
            '<w:p><w:r><w:t>Title</w:t></w:r></w:p>'
            f'<w:p><w:r><w:t>Existing system</w:t></w:r><w:r><w:drawing>{group}</w:drawing></w:r></w:p>'
        )
        converted = make_docx(
            '<w:p><w:bookmarkStart w:id="1" w:name="vno-untouched-0"/>'
            f'<w:r><w:t>Title</w:t></w:r><w:r><w:drawing>{group}</w:drawing></w:r></w:p>'
            '<w:p><w:r><w:t>Existing system</w:t></w:r></w:p>'
        )
        result = patcher.postprocess_writer_docx(converted, source_docx=source)
        xml = zipfile.ZipFile(io.BytesIO(result)).read("word/document.xml").decode()
        self.assertEqual(len(re.findall(r'name="Group 368"', xml)), 1)
        self.assertLess(xml.find("Existing system"), xml.find('name="Group 368"'))

    def test_deleted_connector_is_not_reinserted(self):
        marker = "VNO_SHAPE_MUTATION_" + json.dumps(
            {"type": "delete", "anchorName": "Straight Connector 1", "shapeName": "Straight Connector 1"},
            separators=(",", ":"),
        ).encode().hex()
        source = make_docx(
            '<w:p><w:r><w:drawing><wp:anchor><wp:docPr id="1" name="Straight Connector 1"/>'
            '<wps:wsp><a:prstGeom prst="line"><a:avLst/></a:prstGeom></wps:wsp>'
            '</wp:anchor></w:drawing></w:r></w:p>'
        )
        converted = make_docx(
            f'<w:p><w:r><w:t>{marker}</w:t></w:r></w:p>'
            '<w:p><w:bookmarkStart w:id="1" w:name="vno-untouched-0"/>'
            '<w:r><w:t>Body</w:t></w:r></w:p>'
        )
        result = patcher.postprocess_writer_docx(converted, source_docx=source)
        xml = zipfile.ZipFile(io.BytesIO(result)).read("word/document.xml").decode()
        self.assertNotIn("Straight Connector 1", xml)
        self.assertNotIn("VNO_SHAPE_MUTATION_", xml)
        self.assertEqual(len(re.findall(r"<wps:wsp\b", xml)), 0)

    def test_nested_table_properties_and_textbox_anchor_slot_survive_save(self):
        textbox = (
            '<wp:anchor behindDoc="1"><wp:docPr id="41" name="TextBox 1"/>'
            '<wps:wsp><wps:txbx><w:txbxContent><w:p><w:r><w:t>Nested note</w:t></w:r></w:p>'
            '</w:txbxContent></wps:txbx></wps:wsp></wp:anchor>'
        )
        source_body = (
            '<w:p><w:r><w:t>Before table</w:t></w:r></w:p>'
            '<w:tbl><w:tblPr><w:tblW w:w="9000" w:type="dxa"/></w:tblPr>'
            '<w:tblGrid><w:gridCol w:w="9000"/></w:tblGrid><w:tr><w:trPr><w:trHeight w:val="420"/></w:trPr>'
            '<w:tc><w:tcPr><w:tcW w:w="9000" w:type="dxa"/><w:vAlign w:val="center"/></w:tcPr>'
            '<w:p><w:r><w:t>Outer cell</w:t></w:r></w:p>'
            '<w:tbl><w:tblPr><w:tblW w:w="3200" w:type="dxa"/></w:tblPr>'
            '<w:tblGrid><w:gridCol w:w="3200"/></w:tblGrid><w:tr><w:trPr><w:trHeight w:val="360"/></w:trPr>'
            '<w:tc><w:tcPr><w:tcW w:w="3200" w:type="dxa"/><w:vAlign w:val="bottom"/></w:tcPr>'
            '<w:p><w:r><w:t>Nested cell</w:t></w:r></w:p>'
            f'<w:p><w:r><w:drawing>{textbox}</w:drawing></w:r></w:p>'
            '</w:tc></w:tr></w:tbl></w:tc></w:tr></w:tbl>'
            '<w:p><w:r><w:t>After table</w:t></w:r></w:p>'
        )
        converted_textbox = textbox.replace('id="41" name="TextBox 1"', 'id="7" name="Frame 7"')
        converted_body = (
            '<w:p><w:bookmarkStart w:id="1" w:name="vno-untouched-0"/>'
            '<w:r><w:t>Before table</w:t></w:r></w:p>'
            f'<w:p><w:bookmarkStart w:id="2" w:name="vno-untouched-1"/><w:r><w:drawing>{converted_textbox}</w:drawing></w:r></w:p>'
            '<w:tbl><w:tblPr><w:tblW w:w="8800" w:type="dxa"/></w:tblPr>'
            '<w:tblGrid><w:gridCol w:w="8800"/></w:tblGrid><w:tr><w:trPr><w:trHeight w:val="500"/></w:trPr>'
            '<w:tc><w:tcPr><w:tcW w:w="8800" w:type="dxa"/><w:vAlign w:val="top"/></w:tcPr>'
            '<w:p><w:r><w:t>Outer cell</w:t></w:r></w:p>'
            '<w:tbl><w:tblPr><w:tblW w:w="3000" w:type="dxa"/></w:tblPr>'
            '<w:tblGrid><w:gridCol w:w="3000"/></w:tblGrid><w:tr><w:trPr><w:trHeight w:val="300"/></w:trPr>'
            '<w:tc><w:tcPr><w:tcW w:w="3000" w:type="dxa"/><w:vAlign w:val="top"/></w:tcPr>'
            '<w:p><w:r><w:t>Nested cell</w:t></w:r></w:p></w:tc></w:tr></w:tbl></w:tc></w:tr></w:tbl>'
            '<w:p><w:bookmarkStart w:id="3" w:name="vno-untouched-2"/>'
            '<w:r><w:t>After table</w:t></w:r></w:p>'
        )
        source = make_docx(source_body)
        converted = make_docx(converted_body)

        result = patcher.postprocess_writer_docx(converted, source_docx=source)
        xml = zipfile.ZipFile(io.BytesIO(result)).read("word/document.xml").decode()
        self.assertIn('<w:tblW w:w="3200"', xml, xml)
        nested_start = xml.index('<w:tblW w:w="3200"')
        self.assertIn('<w:trHeight w:val="360"/>', xml[nested_start:])
        self.assertIn('<w:vAlign w:val="bottom"/>', xml[nested_start:])
        self.assertEqual(len(re.findall(r'<wp:docPr\b[^>]*\bid="(\d+)"', xml)),
                         len(set(re.findall(r'<wp:docPr\b[^>]*\bid="(\d+)"', xml))))
        self.assertEqual(len(re.findall(r'name="TextBox 1"', xml)), 1)
        self.assertLess(xml.index("Nested cell"), xml.index('name="TextBox 1"'))
        self.assertLess(xml.index('name="TextBox 1"'), xml.index("After table"))


if __name__ == "__main__":
    unittest.main()
