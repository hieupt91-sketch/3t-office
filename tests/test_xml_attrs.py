"""Chốt hành vi của `_xml_attrs()` — hàm đọc thuộc tính XML nóng nhất của đường lưu.

VÌ SAO CÓ BÀI NÀY
-----------------
`_xml_attrs()` bị gọi 4.342.585 lần cho MỘT lần lưu bảng tính khách `lan14.xlsx`
(cProfile: 40,35 s cộng dồn, 18,78 s của chính nó, kéo theo `_is_xml_name_char`
33.503.560 lần / 17,79 s). Ngày 19/11/2026 nó được viết lại từ vòng lặp từng ký tự
trong Python sang MỘT regex biên dịch sẵn ở mức module.

Vì hàm này quyết định mọi bước "sửa theo tệp gốc" (công thức, ô chuỗi rỗng, ô lỗi,
liên kết ngoài), một thay đổi nhỏ về hành vi sẽ làm SAI nội dung tệp lưu ra chứ không
chỉ chậm. Bài kiểm này khóa đúng những trường hợp biên đã dò tay khi viết lại, để lần
sau ai tối ưu tiếp cũng phải giữ nguyên hành vi.

Khi viết lại đã nghiệm thu bằng cách so bản cũ với bản mới trên **8.142.174 chuỗi
thuộc tính thật** lấy từ mọi phần XML của lan01/lan06/lan14/lan23: 0 lệch.
"""

from __future__ import annotations

import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "adapters" / "libreoffice" / "common"))

import ooxml_zip_patch as patcher  # noqa: E402


class XmlAttrsTests(unittest.TestCase):
    def test_truong_hop_thuong(self):
        self.assertEqual(patcher._xml_attrs(""), {})
        self.assertEqual(patcher._xml_attrs("   "), {})
        self.assertEqual(patcher._xml_attrs('r="A1"'), {"r": "A1"})
        self.assertEqual(patcher._xml_attrs(" r='A1' s=\"3\""), {"r": "A1", "s": "3"})
        self.assertEqual(
            patcher._xml_attrs(' s="5" t="n" cm="1"'), {"s": "5", "t": "n", "cm": "1"}
        )
        self.assertEqual(patcher._xml_attrs('a="" b=\'\''), {"a": "", "b": ""})

    def test_ten_co_dau_hai_cham_gach(self):
        """Tên thuộc tính của ODF/OOXML có `:`, `-`, `.`; giá trị có chữ Việt."""
        self.assertEqual(patcher._xml_attrs('foo:bar.baz-qux="v"'), {"foo:bar.baz-qux": "v"})
        self.assertEqual(patcher._xml_attrs('a-b_c.d:e="1"'), {"a-b_c.d:e": "1"})
        self.assertEqual(
            patcher._xml_attrs('table:name="Nguyễn Văn A"'), {"table:name": "Nguyễn Văn A"}
        )
        # `\w` trong Python khớp cả chữ có dấu, giống `str.isalnum()` của bản cũ.
        self.assertEqual(patcher._xml_attrs('số="1"'), {"số": "1"})

    def test_giai_thuc_the_xml(self):
        self.assertEqual(patcher._xml_attrs('a="&quot;x&quot;"'), {"a": '"x"'})
        self.assertEqual(patcher._xml_attrs('a="&amp;&lt;&gt;&#65;&#x42;"'), {"a": "&<>AB"})
        # JSON trong thuộc tính vno: (đường định dạng số kế toán đi qua đây).
        self.assertEqual(
            patcher._xml_attrs('vno:number-format="{&quot;category&quot;:&quot;accounting&quot;}"'),
            {"vno:number-format": '{"category":"accounting"}'},
        )

    def test_nhay_don_va_nhay_kep_long_nhau(self):
        self.assertEqual(
            patcher._xml_attrs("x=\"a'b\" y='a\"b'"), {"x": "a'b", "y": 'a"b'}
        )

    def test_khoang_trang_quanh_dau_bang(self):
        self.assertEqual(patcher._xml_attrs('a = "1"'), {"a": "1"})
        self.assertEqual(patcher._xml_attrs("a\t=\r\n'x'"), {"a": "x"})

    def test_trung_ten_thi_lan_sau_thang(self):
        self.assertEqual(patcher._xml_attrs('r="A1" r="B2"'), {"r": "B2"})

    def test_khong_khoang_trang_giua_hai_thuoc_tinh(self):
        self.assertEqual(patcher._xml_attrs('a="1"b="2"'), {"a": "1", "b": "2"})

    def test_dau_vao_hong_bo_qua_dung_cho(self):
        """Những ca này đã dò tay để bản viết lại khớp đúng vòng lặp cũ."""
        self.assertEqual(patcher._xml_attrs('abc def="1"'), {"def": "1"})
        self.assertEqual(patcher._xml_attrs('a=b="1"'), {"b": "1"})
        self.assertEqual(patcher._xml_attrs('a=="1"'), {})
        self.assertEqual(patcher._xml_attrs('="1"'), {})
        self.assertEqual(patcher._xml_attrs("----"), {})
        # Nháy không đóng ở cuối: thuộc tính dở dang bị bỏ, phần trước vẫn giữ.
        self.assertEqual(patcher._xml_attrs('a="1" b="2'), {"a": "1"})
        self.assertEqual(patcher._xml_attrs('a="1'), {})
        # Nháy lệch ở giữa: giá trị chạy tới dấu nháy kế tiếp, đúng như `str.find` cũ.
        self.assertEqual(patcher._xml_attrs('a="1 b=2 c="3"'), {"a": "1 b=2 c="})

    def test_gia_tri_nhieu_dong(self):
        self.assertEqual(patcher._xml_attrs('a="x\ny"'), {"a": "x\ny"})
        self.assertEqual(patcher._xml_attrs('a="x"\n\tb="y"'), {"a": "x", "b": "y"})


if __name__ == "__main__":
    unittest.main()
