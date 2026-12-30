"""Lưu PPTX: trên slide đã sửa, hình nào chưa đụng tới phải giữ nguyên XML gốc (biểu đồ nhiều dãy số, đoạn trống...)."""
import html
import io
import json
import unittest
import zipfile

from adapters.libreoffice.common import ooxml_zip_patch as patcher

NS = (
    'xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" '
    'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" '
    'xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main"'
)
REL = "http://schemas.openxmlformats.org/officeDocument/2006/relationships"
CHART_NS = 'xmlns:c="http://schemas.openxmlformats.org/drawingml/2006/chart"'


def sp(shape_id, name, text, xfrm='<a:xfrm><a:off x="100" y="200"/><a:ext cx="300" cy="400"/></a:xfrm>', ph=""):
    props = f"<p:spPr>{xfrm}</p:spPr>" if xfrm else "<p:spPr/>"
    return (
        f'<p:sp><p:nvSpPr><p:cNvPr id="{shape_id}" name="{name}"/><p:cNvSpPr/><p:nvPr>{ph}</p:nvPr></p:nvSpPr>{props}'
        f"<p:txBody><a:bodyPr/><a:p><a:r><a:t>{text}</a:t></a:r></a:p></p:txBody></p:sp>"
    )


def chart(shape_id, name, rid):
    return (
        f'<p:graphicFrame><p:nvGraphicFramePr><p:cNvPr id="{shape_id}" name="{name}"/><p:cNvGraphicFramePr/><p:nvPr/>'
        f'</p:nvGraphicFramePr><p:xfrm><a:off x="10" y="20"/><a:ext cx="30" cy="40"/></p:xfrm><a:graphic><a:graphicData '
        f'uri="http://schemas.openxmlformats.org/drawingml/2006/chart"><c:chart {CHART_NS} r:id="{rid}"/></a:graphicData>'
        "</a:graphic></p:graphicFrame>"
    )


def package(slide_shapes, chart_xml, layout="<p:sldLayout/>", embedded=False):
    parts = {
        "[Content_Types].xml": '<Types xmlns="x"><Default Extension="rels" ContentType="r"/><Default Extension="xml" ContentType="x"/>'
        + ('<Default Extension="xlsx" ContentType="application/xlsx"/>' if embedded else "")
        + '<Override PartName="/ppt/charts/chart1.xml" ContentType="chart+xml"/></Types>',
        "_rels/.rels": f'<Relationships><Relationship Id="rId1" Type="{REL}/officeDocument" Target="ppt/presentation.xml"/></Relationships>',
        "ppt/presentation.xml": f"<p:presentation {NS}/>",
        "ppt/_rels/presentation.xml.rels": f'<Relationships><Relationship Id="rId1" Type="{REL}/slide" Target="slides/slide1.xml"/></Relationships>',
        "ppt/slides/slide1.xml": f'<?xml version="1.0" encoding="UTF-8"?><p:sld {NS}><p:cSld><p:spTree><p:nvGrpSpPr><p:cNvPr id="1" name=""/>'
        f"</p:nvGrpSpPr><p:grpSpPr/>{slide_shapes}</p:spTree></p:cSld></p:sld>",
        "ppt/slides/_rels/slide1.xml.rels": f'<Relationships><Relationship Id="rId1" Type="{REL}/slideLayout" Target="../slideLayouts/slideLayout1.xml"/>'
        f'<Relationship Id="rId2" Type="{REL}/chart" Target="../charts/chart1.xml"/></Relationships>',
        "ppt/slideLayouts/slideLayout1.xml": layout,
        "ppt/charts/chart1.xml": chart_xml,
    }
    if embedded:
        parts["ppt/charts/_rels/chart1.xml.rels"] = (
            f'<Relationships><Relationship Id="rId1" Type="{REL}/package" Target="../embeddings/so.xlsx"/></Relationships>'
        )
        parts["ppt/embeddings/so.xlsx"] = "so lieu goc"
    out = io.BytesIO()
    with zipfile.ZipFile(out, "w") as z:
        for name, data in parts.items():
            z.writestr(name, data)
    return out.getvalue()


def fodp(kept):
    attr = html.escape(json.dumps(kept), quote=True)
    return f'<draw:page draw:name="p1" vno:src-slide="ppt/slides/slide1.xml" vno:src-shapes="{attr}"></draw:page>'


def read(data):
    with zipfile.ZipFile(io.BytesIO(data)) as z:
        return {n: z.read(n).decode("utf-8") for n in z.namelist()}


class KeepUntouchedShapesTests(unittest.TestCase):
    def setUp(self):
        self.source = package(
            chart(4, "Chart 3", "rId2") + sp(5, "Chữ", "  hai  cách "), "<c:chartSpace>hai dãy số</c:chartSpace>", embedded=True
        )
        self.built = package(chart(9, "Chart 3", "rId2") + sp(10, "Chữ", "hai cách") + sp(11, "Mới", "mới"), "<c:chartSpace>một dãy</c:chartSpace>")

    def test_chart_text_and_embedded_workbook_come_back(self):
        parts = read(patcher._restore_untouched_slides(self.built, self.source, fodp([["Chart 3", "Chart 3", None], ["Chữ", "Chữ", None]])))
        slide = parts["ppt/slides/slide1.xml"]
        self.assertIn("  hai  cách ", slide)
        self.assertIn("mới", slide)
        # mã hình của bản lưu được giữ vì hiệu ứng động trỏ vào mã đó
        self.assertIn('id="9" name="Chart 3"', slide)
        self.assertIn('id="10" name="Chữ"', slide)
        charts = [n for n, d in parts.items() if n.startswith("ppt/charts/") and "hai dãy số" in d]
        self.assertEqual(len(charts), 1)
        self.assertFalse(any("một dãy" in d for d in parts.values()))
        self.assertIn("so lieu goc", parts.values())
        self.assertIn(f'PartName="/{charts[0]}"', parts["[Content_Types].xml"])
        self.assertIn('Extension="xlsx"', parts["[Content_Types].xml"])

    def test_moved_and_resized_shape_keeps_content_with_new_box(self):
        moved = {"box": [150, 260, 500, 400], "was": [101, 200, 300, 400]}
        slide = read(patcher._restore_untouched_slides(self.built, self.source, fodp([["Chữ", "Chữ", moved]])))["ppt/slides/slide1.xml"]
        self.assertIn('<a:off x="149" y="260"/><a:ext cx="500" cy="400"/>', slide)
        self.assertIn("  hai  cách ", slide)

    def test_moved_placeholder_gets_its_own_position(self):
        ph = '<p:ph type="title"/>'
        source = package(sp(2, "Title 1", "gốc", xfrm="", ph=ph), "<c/>")
        built = package(sp(7, "Title 1", "dựng lại", ph=ph), "<c/>")
        moved = {"box": [1, 2, 3, 4], "was": [0, 0, 3, 4]}
        slide = read(patcher._restore_untouched_slides(built, source, fodp([["Title 1", "Title 1", moved]])))["ppt/slides/slide1.xml"]
        self.assertIn('<p:spPr><a:xfrm><a:off x="1" y="2"/><a:ext cx="3" cy="4"/></a:xfrm></p:spPr>', slide)
        self.assertIn("gốc", slide)

    def test_edited_placeholder_goes_back_to_the_layout_frame(self):
        source = package(sp(2, "Title 1", "gốc", xfrm="", ph='<p:ph type="title" idx="4"/>') + sp(3, "Hình", "gốc"), "<c/>")
        grown = '<a:xfrm><a:off x="100" y="-900"/><a:ext cx="300" cy="9000"/></a:xfrm>'
        built = package(sp(7, "Title 1", "đã sửa", xfrm=grown, ph='<p:ph type="title"/>') + sp(8, "Hình", "đã sửa 2", xfrm=grown), "<c/>")
        slide = read(patcher._restore_untouched_slides(built, source, fodp([["Title 1", "Title 1", "box"], ["Hình", "Hình", "box"]])))["ppt/slides/slide1.xml"]
        self.assertNotIn("-900", slide)
        self.assertIn('<p:ph type="title" idx="4"/>', slide)
        self.assertIn('<p:spPr><a:xfrm><a:off x="100" y="200"/><a:ext cx="300" cy="400"/></a:xfrm></p:spPr>', slide)
        self.assertIn("đã sửa 2", slide)
        self.assertNotIn("gốc", slide)

    def test_uncertain_cases_keep_the_rebuilt_package(self):
        kept = [["Chữ", "Chữ", None]]
        other_layout = package(sp(5, "Chữ", "gốc"), "<c/>", layout="<p:sldLayout>khác</p:sldLayout>")
        twins = package(sp(5, "Chữ", "gốc") + sp(6, "Chữ", "gốc 2"), "<c/>")
        for source in (other_layout, twins):
            self.assertEqual(patcher._restore_untouched_slides(self.built, source, fodp(kept)), self.built)
        self.assertEqual(patcher._restore_untouched_slides(self.built, self.source, fodp([["Không có", "Chữ", None]])), self.built)

    def test_spaces_written_as_text_s_are_read_as_spaces(self):
        text = patcher._TEXT_S_RE.sub(lambda m: " " * int(m.group(1) or 1), 'a<text:s/>b<text:s text:c="3"/>c<text:span>d</text:span>')
        self.assertEqual(text, "a b   c<text:span>d</text:span>")


if __name__ == "__main__":
    unittest.main()
