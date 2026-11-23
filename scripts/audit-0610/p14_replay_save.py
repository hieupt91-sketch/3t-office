"""P14: chay lai duong luu DOCX that (main.VnOfficeApi.save_document_in_place) tu HTML da xuat cua app.
Chay: python scripts/audit-0610/p14_replay_save.py <export.html> <source.docx> <out.docx> [...bo ba tiep]"""
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
import main  # noqa: E402

import os  # noqa: E402

capture_dir = os.environ.get("P14_CAPTURE")
if capture_dir:
    # Giu dau vao cua postprocess_writer_docx (ban LibreOffice chuyen tu HTML) de go loi khong can chay lai soffice
    _patch = main._ooxml_zip_patch()

    _orig = _patch.postprocess_writer_docx

    def _capturing(docx_bytes, **kwargs):
        Path(capture_dir).mkdir(parents=True, exist_ok=True)
        Path(capture_dir, "converted.docx").write_bytes(docx_bytes)
        return _orig(docx_bytes, **kwargs)

    _patch.postprocess_writer_docx = _capturing

api = main.VnOfficeApi()
args = sys.argv[1:]
for i in range(0, len(args), 3):
    html_path, src, out = args[i:i + 3]
    html = Path(html_path).read_text(encoding="utf-8")
    res = api.save_document_in_place(html, "writer", out, src)
    print(Path(out).name, (res or {}).get("status"), str(res)[:160] if (res or {}).get("status") != "ok" else "")
