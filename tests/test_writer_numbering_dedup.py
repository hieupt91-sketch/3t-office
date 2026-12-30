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
import json
from pathlib import Path
import re
import unittest
import urllib.parse
import xml.etree.ElementTree as ET
import zipfile

from adapters.libreoffice.common.ooxml_zip_patch import (
    _merge_writer_numbering,
    _writer_dedupe_numbering_xml,
    _writer_numbering_blocks,
    _writer_postprocess_numbering_dedup,
    postprocess_writer_docx,
    postprocess_writer_run_effects,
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


def _fixture_package(numbering: str | None, document_num_ids: list[int], styles_num_ids: list[int]) -> bytes:
    document = (
        '<?xml version="1.0"?><w:document xmlns:w="%s"><w:body>' % _W
        + "".join(
            f'<w:p><w:pPr><w:numPr><w:numId w:val="{num_id}"/></w:numPr></w:pPr>'
            f'<w:r><w:t>Fixture {num_id}</w:t></w:r></w:p>'
            for num_id in document_num_ids
        )
        + "<w:sectPr/></w:body></w:document>"
    )
    styles = (
        ('<?xml version="1.0"?><w:styles xmlns:w="%s">' % _W)
        + '<w:style w:type="paragraph" w:styleId="FixtureStyle"><w:pPr>'
        + "".join(f'<w:numPr><w:numId w:val="{num_id}"/></w:numPr>' for num_id in styles_num_ids)
        + "</w:pPr></w:style></w:styles>"
    )
    buf = io.BytesIO()
    with zipfile.ZipFile(buf, "w", zipfile.ZIP_DEFLATED) as package:
        package.writestr("word/document.xml", document)
        package.writestr("word/styles.xml", styles)
        if numbering is not None:
            package.writestr("word/numbering.xml", numbering)
    return buf.getvalue()


def _package_entry(docx: bytes, name: str) -> str:
    with zipfile.ZipFile(io.BytesIO(docx)) as package:
        return package.read(name).decode("utf-8")


def _num_semantic_keys(numbering: str) -> list[str]:
    keys = []
    for block in _writer_numbering_blocks(numbering)[1]:
        abstract = re.search(r'<w:abstractNumId\b[^>]*w:val="(\d+)"', block)
        normalized = re.sub(r'<w:lvlOverride\b[^>]*>[\s\S]*?</w:lvlOverride\s*>', "", block)
        normalized = re.sub(r'\s+w:numId="\d+"', "", normalized)
        keys.append(f"{abstract.group(1) if abstract else 'missing'}|{normalized}")
    return keys


class WriterNumberingDedupTests(unittest.TestCase):
    def test_lists_of_the_source_that_look_alike_stay_separate(self):
        """Danh sách thứ hai "bắt đầu lại từ 1" dùng chung kiểu với danh sách đầu: từng bị gộp nên mất hẳn số khi lưu."""
        numbering = (
            f'<w:numbering xmlns:w="{_W}">' + _abstract(1)
            + '<w:num w:numId="1"><w:abstractNumId w:val="1"/></w:num>'
            + '<w:num w:numId="2"><w:abstractNumId w:val="1"/><w:lvlOverride w:ilvl="0"><w:startOverride w:val="1"/></w:lvlOverride></w:num>'
            + '<w:num w:numId="3"><w:abstractNumId w:val="1"/></w:num></w:numbering>'
        )
        source = _fixture_package(numbering, [1, 2], [])
        saved = _writer_postprocess_numbering_dedup(_fixture_package(numbering, [1, 2, 3], []), source)
        self.assertEqual(re.findall(r'<w:num w:numId="(\d+)"', _package_entry(saved, "word/numbering.xml")), ["1", "2"])
        self.assertIn("startOverride", _package_entry(saved, "word/numbering.xml"))
        self.assertEqual(re.findall(r'<w:numId w:val="(\d+)"', _package_entry(saved, "word/document.xml")), ["1", "2", "1"])

    def test_real_save_fixture_dedupes_211_nums_and_repairs_references(self):
        """The supplied 0.9.18 output is the regression fixture, not synthetic data."""
        fixture_dir = Path(__file__).parent / "fixtures" / "doc_s01"
        numbering = (fixture_dir / "after_save_numbering.xml").read_text(encoding="utf-8")
        self.assertEqual((_count_abstract(numbering), _count_num(numbering)), (91, 211))

        deduped, id_map = _writer_dedupe_numbering_xml(numbering)
        self.assertEqual((_count_abstract(deduped), _count_num(deduped)), (90, 90))
        self.assertEqual(len(_num_semantic_keys(deduped)), len(set(_num_semantic_keys(deduped))))
        self.assertEqual({id_map[1082], id_map[1083], id_map[1084]}, {1001})
        self.assertEqual(id_map[1202], 1002)
        self.assertEqual(_writer_dedupe_numbering_xml(deduped), (deduped, {}))

        # Exercise the same final package pass used by the production
        # postprocess path.  Both document.xml and styles.xml contain real
        # duplicate/legacy references; every result must point at a kept num.
        package = _fixture_package(
            numbering,
            [1, 2, 3, 5, 6, 7, 1082, 1083, 1202],
            [1, 2, 3, 5, 6, 7, 1202],
        )
        patched = _writer_postprocess_numbering_dedup(package)
        final_numbering = _package_entry(patched, "word/numbering.xml")
        kept_ids = {
            int(match.group(1))
            for match in re.finditer(r'<w:num\b[^>]*w:numId="(\d+)"', final_numbering)
        }
        refs = [
            int(match.group(1))
            for name in ("word/document.xml", "word/styles.xml")
            for match in re.finditer(r'<w:numId\b[^>]*w:val="(\d+)"', _package_entry(patched, name))
        ]
        self.assertTrue(set(refs) <= kept_ids, (set(refs), kept_ids))
        self.assertEqual(
            re.findall(r'<w:numId\b[^>]*w:val="(\d+)"', _package_entry(patched, "word/document.xml"))[-3:],
            ["1001", "1001", "1002"],
        )
        self.assertEqual(
            re.findall(r'<w:numId\b[^>]*w:val="(\d+)"', _package_entry(patched, "word/styles.xml")),
            ["1", "2", "3", "5", "6", "7", "1002"],
        )

        # The actual production merge entry point must also apply the final
        # fixture cleanup when the converted package carries this numbering.
        source = _fixture_package(None, [], [])
        converted = _fixture_package(numbering, [1082, 1202], [1, 2, 3, 5, 6, 7])
        production_result = postprocess_writer_docx(converted, source_docx=source)
        production_result = postprocess_writer_run_effects(
            production_result,
            source_html='<ol data-vno-multilevel-config="%5B%5D"></ol>',
        )
        production_numbering = _package_entry(production_result, "word/numbering.xml")
        self.assertEqual((_count_abstract(production_numbering), _count_num(production_numbering)), (90, 90))
        stable_counts = []
        for _ in range(5):
            production_result = _writer_postprocess_numbering_dedup(production_result)
            stable = _package_entry(production_result, "word/numbering.xml")
            stable_counts.append((_count_abstract(stable), _count_num(stable)))
        self.assertEqual(stable_counts, [(90, 90)] * 5)

    def test_full_dirty_save_pipeline_does_not_append_semantically_same_lists(self):
        """Reproduce the production postprocess order, including the late list pass.

        LibreOffice may renumber the converted package between saves.  The old
        id-only merge therefore sees the same definitions as new, and the
        custom-list pass used to append another copy after the merge.
        """
        levels = [{"format": "decimal", "prefix": "", "suffix": ".", "start": 1,
                   "numberCm": 0.0, "textCm": 0.635, "suffixType": "tab",
                   "includeParents": False} for _ in range(9)]
        encoded = urllib.parse.quote(json.dumps(levels, ensure_ascii=False, separators=(",", ":")))
        source_html = (
            f'<ol class="vno-ml-custom" data-vno-multilevel-config="{encoded}">'
            "<li>Muc 11</li><li>Muc 21</li><li>Muc 31</li><li>Muc 41</li><li>Muc 51</li></ol>"
        )

        source = _build_docx(list(range(9)))
        counts = []
        for base in (10, 20, 30, 40, 50):
            converted = _build_docx(list(range(base, base + 9)))
            out = postprocess_writer_docx(converted, source_docx=source, source_html=source_html)
            out = postprocess_writer_run_effects(out, source_html=source_html)
            numbering = _numbering_of(out)
            counts.append((_count_abstract(numbering), _count_num(numbering)))
            with zipfile.ZipFile(io.BytesIO(out)) as package:
                self.assertIsNone(package.testzip())
                ET.fromstring(package.read("word/numbering.xml"))
                ET.fromstring(package.read("word/document.xml"))
            source = out

        self.assertEqual(counts, [(19, 19)] * 5, counts)

    def test_custom_multilevel_pass_reuses_existing_semantic_definition(self):
        levels = [{"format": "decimal", "prefix": "", "suffix": ".", "start": 1,
                   "numberCm": 0.0, "textCm": 0.635, "suffixType": "tab",
                   "includeParents": False} for _ in range(9)]
        encoded = urllib.parse.quote(json.dumps(levels, separators=(",", ":")))
        source_html = f'<ol data-vno-multilevel-config="{encoded}"><li>Muc 1</li></ol>'
        current = _build_docx([0])
        counts = []
        for _ in range(5):
            current = postprocess_writer_run_effects(current, source_html=source_html)
            counts.append((_count_abstract(_numbering_of(current)), _count_num(_numbering_of(current))))
        self.assertTrue(all(pair == counts[0] for pair in counts), counts)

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
