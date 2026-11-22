"""P14: settings.xml của DOCX lưu từ Writer phải giữ chế độ xem Bố cục in và ngôn ngữ phông chủ đề của tệp nguồn."""

from __future__ import annotations

import io
import unittest
import zipfile

from adapters.libreoffice.common.ooxml_zip_patch import (
    _writer_apply_view_mode_to_settings,
    _writer_copy_source_late_settings,
    postprocess_writer_docx,
)

W = 'xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"'


def _zip(parts: dict[str, str]) -> bytes:
    buffer = io.BytesIO()
    with zipfile.ZipFile(buffer, "w") as archive:
        for name, text in parts.items():
            archive.writestr(name, text)
    return buffer.getvalue()


def _doc(body: str) -> str:
    return f'<?xml version="1.0" encoding="UTF-8"?><w:document {W}><w:body>{body}<w:sectPr/></w:body></w:document>'


SOURCE_SETTINGS = (
    f'<?xml version="1.0" encoding="UTF-8"?><w:settings {W} '
    'xmlns:w14="http://schemas.microsoft.com/office/word/2010/wordml">'
    '<w:zoom w:percent="100"/><w:defaultTabStop w:val="720"/>'
    '<w:compat><w:compatSetting w:name="compatibilityMode" w:uri="http://schemas.microsoft.com/office/word" w:val="15"/></w:compat>'
    '<w:rsids><w:rsidRoot w:val="00112233"/></w:rsids>'
    '<w:themeFontLang w:val="vi-VN"/>'
    '<w:clrSchemeMapping w:bg1="light1" w:t1="dark1" w:bg2="light2" w:t2="dark2" w:accent1="accent1" w:accent2="accent2"'
    ' w:accent3="accent3" w:accent4="accent4" w:accent5="accent5" w:accent6="accent6" w:hyperlink="hyperlink"'
    ' w:followedHyperlink="followedHyperlink"/>'
    '<w:decimalSymbol w:val=","/><w:listSeparator w:val=","/><w14:docId w14:val="1234ABCD"/>'
    '</w:settings>'
)
# Như LibreOffice ghi sau khi nhập HTML: có <w:view w:val="web"/>, mất themeFontLang/clrSchemeMapping.
LIBREOFFICE_SETTINGS = (
    f'<?xml version="1.0" encoding="UTF-8"?><w:settings {W}>'
    '<w:view w:val="web"/><w:zoom w:percent="100"/><w:defaultTabStop w:val="1134"/>'
    '<w:compat><w:compatSetting w:name="compatibilityMode" w:uri="http://schemas.microsoft.com/office/word" w:val="12"/></w:compat>'
    '</w:settings>'
)


class WriterDocxSaveSettingsP14Tests(unittest.TestCase):
    def _save(self, html: str) -> str:
        source = _zip({
            "word/document.xml": _doc('<w:p><w:r><w:t>Đoạn một</w:t></w:r></w:p>'),
            "word/settings.xml": SOURCE_SETTINGS,
        })
        converted = _zip({
            "word/document.xml": _doc('<w:p><w:r><w:t>Đoạn một ZQ</w:t></w:r></w:p>'),
            "word/settings.xml": LIBREOFFICE_SETTINGS,
        })
        saved = postprocess_writer_docx(converted, source_docx=source, source_html=html)
        with zipfile.ZipFile(io.BytesIO(saved)) as archive:
            return archive.read("word/settings.xml").decode("utf-8")

    def test_edited_save_does_not_open_in_web_layout(self):
        settings = self._save('<p id="vno-edited-0">Đoạn một ZQ</p>')
        self.assertNotIn('<w:view w:val="web"/>', settings)

    def test_explicit_web_layout_marker_is_still_honoured(self):
        settings = self._save('<p id="vno-edited-0">Đoạn một ZQ</p><!--vno-view-mode:webLayout-->')
        self.assertIn('<w:view w:val="web"/>', settings)

    def test_theme_font_language_and_colour_mapping_come_from_source(self):
        settings = self._save('<p id="vno-edited-0">Đoạn một ZQ</p>')
        self.assertIn('<w:themeFontLang w:val="vi-VN"/>', settings)
        self.assertIn('<w:clrSchemeMapping ', settings)
        self.assertIn('<w:decimalSymbol w:val=","/>', settings)
        # Thứ tự schema: compat < themeFontLang < clrSchemeMapping < decimalSymbol < listSeparator
        order = [settings.index(tag) for tag in (
            "</w:compat>", "<w:themeFontLang", "<w:clrSchemeMapping", "<w:decimalSymbol", "<w:listSeparator")]
        self.assertEqual(order, sorted(order))

    def test_copy_inserts_before_later_elements_and_keeps_existing(self):
        target = (
            f'<w:settings {W}><w:compat/><w:shapeDefaults/><w:listSeparator w:val=";"/></w:settings>'
        )
        result = _writer_copy_source_late_settings(target, SOURCE_SETTINGS)
        self.assertLess(result.index("<w:themeFontLang"), result.index("<w:shapeDefaults"))
        self.assertLess(result.index("<w:decimalSymbol"), result.index("<w:listSeparator"))
        self.assertIn('<w:listSeparator w:val=";"/>', result)  # phần tử đã có không bị ghi đè
        self.assertEqual(result.count("<w:listSeparator"), 1)

    def test_view_mode_helper_strips_only_web(self):
        settings = f'<w:settings {W}><w:view w:val="web"/><w:zoom w:percent="100"/></w:settings>'
        self.assertNotIn("w:view", _writer_apply_view_mode_to_settings(settings, "<p>x</p>"))
        outline = f'<w:settings {W}><w:view w:val="outline"/></w:settings>'
        self.assertEqual(_writer_apply_view_mode_to_settings(outline, "<p>x</p>"), outline)


if __name__ == "__main__":
    unittest.main()
