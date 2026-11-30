"""DOC-S01 regression: Lưu-khi-đã-sửa nhiều lần KHÔNG được nhân đôi numbering.

Lỗi P0 (mất dữ liệu) trên bản 0.9.16: mỗi lần SỬA rồi LƯU một tài liệu có danh
sách đánh số/bullet, `word/numbering.xml` bị nhân đôi `<w:abstractNum>`/`<w:num>`
(append không dedupe) tới mức .docx không mở lại được.

Test này KHÔNG cần LibreOffice: nó dựng gói .docx tối thiểu rồi chạy thẳng hàm
hậu xử lý thật `postprocess_writer_docx` trong vòng lặp Lưu-khi-đã-sửa N=5 lần
(mỗi lần source_docx = bản đã lưu lần trước, đúng như luồng ghi đè file thật),
và kiểm: số `<w:abstractNum>` ĐỨNG YÊN sau lần lưu đầu + file luôn mở lại được.
"""

from __future__ import annotations

import io
import re
import unittest
import xml.etree.ElementTree as ET
import zipfile

from adapters.libreoffice.common.ooxml_zip_patch import (
    _merge_writer_numbering,
    postprocess_writer_docx,
)

_W = "http://schemas.openxmlformats.org/wordprocessingml/2006/main"

_CONTENT_TYPES = (
    '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
    '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
    '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
    '<Default Extension="xml" ContentType="application/xml"/>'
    '<Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>'
    '<Override PartName="/word/numbering.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.numbering+xml"/>'
    '</Types>'
)
_ROOT_RELS = (
    '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
    '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
    '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>'
    '</Relationships>'
)
_DOC_RELS = (
    '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
    '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
    '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/numbering" Target="numbering.xml"/>'
    '</Relationships>'
)


def _abstract(i: int) -> str:
    return (
        f'<w:abstractNum w:abstractNumId="{i}">'
        f'<w:lvl w:ilvl="0"><w:numFmt w:val="decimal"/><w:lvlText w:val="%1."/></w:lvl>'
        f'<w:lvl w:ilvl="1"><w:numFmt w:val="lowerLetter"/><w:lvlText w:val="%2."/></w:lvl>'
        f'</w:abstractNum>'
    )


def _numbering_xml(ids: list[int]) -> str:
    abstracts = "".join(_abstract(i) for i in ids)
    nums = "".join(
        f'<w:num w:numId="{i + 1}"><w:abstractNumId w:val="{i}"/></w:num>' for i in ids
    )
    return (
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        f'<w:numbering xmlns:w="{_W}">' + abstracts + nums + "</w:numbering>"
    )


def _document_xml(num_ids: list[int]) -> str:
    paras = "".join(
        f'<w:p><w:pPr><w:numPr><w:ilvl w:val="0"/><w:numId w:val="{nid}"/></w:numPr></w:pPr>'
        f'<w:r><w:t>Muc {nid}</w:t></w:r></w:p>'
        for nid in num_ids
    )
    return (
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        f'<w:document xmlns:w="{_W}"><w:body>'
        + paras
        + '<w:sectPr><w:pgSz w:w="11906" w:h="16838"/></w:sectPr>'
        + "</w:body></w:document>"
    )


def _build_docx(ids: list[int]) -> bytes:
    buf = io.BytesIO()
    with zipfile.ZipFile(buf, "w", zipfile.ZIP_DEFLATED) as z:
        z.writestr("[Content_Types].xml", _CONTENT_TYPES)
        z.writestr("_rels/.rels", _ROOT_RELS)
        z.writestr("word/_rels/document.xml.rels", _DOC_RELS)
        z.writestr("word/document.xml", _document_xml([i + 1 for i in ids]))
        z.writestr("word/numbering.xml", _numbering_xml(ids))
    return buf.getvalue()


def _numbering_of(docx: bytes) -> str:
    with zipfile.ZipFile(io.BytesIO(docx)) as z:
        return z.read("word/numbering.xml").decode("utf-8")


def _count_abstract(numbering_xml: str) -> int:
    return len(re.findall(r"<w:abstractNum\b", numbering_xml))


def _count_num(numbering_xml: str) -> int:
    return len(re.findall(r"<w:num\b(?![A-Za-z])", numbering_xml))


class WriterNumberingDedupTests(unittest.TestCase):
    def test_merge_numbering_is_idempotent(self):
        """_merge_writer_numbering phải idempotent: gộp lại bản đã gộp không tăng số lượng."""
        source = _numbering_xml([0, 1])
        converted = _numbering_xml([0, 1])  # LibreOffice chuyển đổi nội dung hiện tại

        merged_once = _merge_writer_numbering(source, converted, 1000)
        first_abstract = _count_abstract(merged_once)
        first_num = _count_num(merged_once)
        # 2 của nguồn + 2 của LibreOffice (đã dời +1000)
        self.assertEqual(first_abstract, 4)
        self.assertEqual(first_num, 4)

        merged = merged_once
        for _ in range(5):
            merged = _merge_writer_numbering(merged, converted, 1000)
            self.assertEqual(_count_abstract(merged), first_abstract,
                             "abstractNum tăng khi gộp lại bản đã gộp (DOC-S01)")
            self.assertEqual(_count_num(merged), first_num,
                             "num tăng khi gộp lại bản đã gộp (DOC-S01)")

    def test_dirty_resave_loop_keeps_numbering_stable_and_reopenable(self):
        """Sửa+Lưu lặp N=5: số abstractNum đứng yên và file luôn mở lại được."""
        source = _build_docx([0, 1])
        original_abstract = _count_abstract(_numbering_of(source))
        self.assertEqual(original_abstract, 2)

        counts = []
        for _ in range(5):
            # LibreOffice chuyển đổi nội dung hiện tại (số danh sách ổn định)
            converted = _build_docx([0, 1])
            out = postprocess_writer_docx(converted, source_docx=source)

            numbering = _numbering_of(out)
            counts.append(_count_abstract(numbering))

            # File phải mở lại được: zip hợp lệ + XML đúng cú pháp
            with zipfile.ZipFile(io.BytesIO(out)) as z:
                self.assertIsNone(z.testzip(), "Gói .docx hỏng sau khi lưu")
                ET.fromstring(z.read("word/numbering.xml"))
                ET.fromstring(z.read("word/document.xml"))

            source = out  # lần lưu kế tiếp ghi đè file → source = bản vừa lưu

        # Sau lần lưu đầu phải ổn định tuyệt đối, KHÔNG tăng dần (lỗi cũ: 4,6,8,10,12)
        self.assertTrue(
            all(c == counts[0] for c in counts),
            f"numbering.xml phình qua các lần lưu (DOC-S01): abstractNum={counts}",
        )
        # Không vượt quá nguồn + một bộ LibreOffice đã dời
        self.assertLessEqual(counts[0], original_abstract * 2 + 1,
                             f"abstractNum quá nhiều sau lần lưu đầu: {counts[0]}")


if __name__ == "__main__":
    unittest.main()
