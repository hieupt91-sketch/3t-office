"""Unit tests for the desktop launch contract; no GUI or SendKeys required."""

import tempfile
import sys
import unittest
import zipfile
from pathlib import Path
from urllib.parse import parse_qs, urlsplit
from unittest.mock import patch

import main


class DesktopLaunchTests(unittest.TestCase):
    def test_app_shortcut_builds_single_app_url(self):
        app_kind, initial_file = main.parse_launch_args(["--app=sheet"])
        self.assertEqual((app_kind, initial_file), ("sheet", None))
        with patch.object(main, "_system_number_separators", return_value=(",", ".")):
            launch_url = main.build_launch_url(app_kind, initial_file)
        query = parse_qs(urlsplit(launch_url).query)
        # Loopback phai la 127.0.0.1 (IPv4), KHONG phai "localhost" (co the ra
        # ::1/IPv6) — xem test_loopback_host_is_ipv4_not_localhost.
        self.assertEqual(urlsplit(launch_url).netloc, "127.0.0.1:8080")
        self.assertEqual(query["app"], ["sheet"])
        self.assertEqual(query["singleApp"], ["1"])
        self.assertEqual(query["numberDecimal"], [","])
        self.assertEqual(query["numberThousands"], ["."])

    def test_file_path_infers_app_and_requests_initial_open(self):
        app_kind, initial_file = main.parse_launch_args([r"C:\Tai lieu\Bao cao.pptx"])
        self.assertEqual(app_kind, "slides")
        self.assertTrue(initial_file.lower().endswith("bao cao.pptx"))
        self.assertEqual(
            main.build_launch_url(app_kind, initial_file),
            "http://127.0.0.1:8080/?app=slides&singleApp=1&openFile=1",
        )

    def test_loopback_host_is_ipv4_not_localhost(self):
        # Regression (man hinh trang khi moi cai): tren Windows "localhost"
        # phan giai ::1 (IPv6) TRUOC 127.0.0.1. Server tinh chi bind IPv4
        # 127.0.0.1, nen mot dich vu la giu ::1:<port> se bi WebView2 noi vao
        # thay vi server that -> cua so trang; app van bind IPv4 OK nen KHONG
        # doi port. URL khoi chay phai ghim loopback IPv4 tuong minh.
        with patch.object(main, "_system_number_separators", return_value=(",", ".")):
            urls = [main.build_launch_url(None, None)]
            for kind in main.VALID_APP_KINDS:
                urls.append(main.build_launch_url(kind, None))
                urls.append(main.build_launch_url(kind, r"C:\\x\\y.docx"))
        for url in urls:
            self.assertIn("127.0.0.1", url)
            self.assertNotIn("localhost", url)
            self.assertEqual(urlsplit(url).hostname, "127.0.0.1")

    def test_webview2_runtime_available_true_when_bundled_runtime_set(self):
        # Khi app kem runtime (WEBVIEW2_RUNTIME_PATH co gia tri) thi coi nhu co
        # runtime, khong hien hop thoai canh bao.
        import webview
        saved = webview.settings.get("WEBVIEW2_RUNTIME_PATH")
        try:
            webview.settings["WEBVIEW2_RUNTIME_PATH"] = r"C:\\app\\tools\\webview2-runtime"
            self.assertTrue(main._webview2_runtime_available())
        finally:
            webview.settings["WEBVIEW2_RUNTIME_PATH"] = saved if saved is not None else ""

    def test_profiles_are_isolated_by_app_and_shared_fallback(self):
        with tempfile.TemporaryDirectory() as temp_dir:
            with patch.object(main, "_user_data_dir", return_value=Path(temp_dir)):
                uris = {kind: main._profile_uri(kind) for kind in (*main.VALID_APP_KINDS, None)}
        self.assertEqual(len(set(uris.values())), 4)
        self.assertIn("lo-profile-writer", uris["writer"])
        self.assertIn("lo-profile-shared", uris[None])

    def test_webview_storage_is_stable_isolated_and_guarded(self):
        with tempfile.TemporaryDirectory() as temp_dir, \
             patch.object(main, "_user_data_dir", return_value=Path(temp_dir)):
            paths = {kind: main._webview_storage_path(kind) for kind in main.VALID_APP_KINDS}
            self.assertEqual(len(set(paths.values())), 3)
            for kind, path in paths.items():
                self.assertEqual(path, Path(temp_dir) / f"webview-storage-{kind}")
                self.assertEqual(path, main._webview_storage_path(kind))
            self.assertEqual(main._webview_storage_path("../unsafe"), paths["writer"])

    def test_webview_migration_seeds_each_new_app_storage(self):
        with tempfile.TemporaryDirectory() as temp_dir, \
             patch.object(main, "_user_data_dir", return_value=Path(temp_dir)):
            root = Path(temp_dir)
            legacy = root / "webview-storage" / "EBWebView"
            legacy.mkdir(parents=True)
            (legacy / "state").write_text("old", encoding="utf-8")
            targets = {kind: main._prepare_webview_storage(kind) for kind in ("writer", "sheet", "slides")}
            for target in targets.values():
                self.assertEqual((target / "EBWebView" / "state").read_text(encoding="utf-8"), "old")
            self.assertTrue(legacy.is_dir())
            (legacy / "state").write_text("new", encoding="utf-8")
            for kind, target in targets.items():
                self.assertEqual(main._prepare_webview_storage(kind), target)
                self.assertEqual((target / "EBWebView" / "state").read_text(encoding="utf-8"), "old")

    def test_webview_migration_tolerates_missing_or_locked_legacy(self):
        with tempfile.TemporaryDirectory() as temp_dir, \
             patch.object(main, "_user_data_dir", return_value=Path(temp_dir)):
            target = main._prepare_webview_storage("writer")
            self.assertFalse(target.exists())
            (Path(temp_dir) / "webview-storage").mkdir()
            with patch.object(main.shutil, "copytree", side_effect=PermissionError("locked")):
                self.assertEqual(main._prepare_webview_storage("writer"), target)
            self.assertFalse(target.exists())
            self.assertEqual(list(Path(temp_dir).glob("webview-migration-*")), [])
            lockfile = Path(temp_dir) / "webview-storage" / "EBWebView" / "lockfile"
            lockfile.parent.mkdir()
            lockfile.touch()
            with patch.object(Path, "open", side_effect=PermissionError("locked")), \
                 patch.object(main.shutil, "copytree") as copytree:
                self.assertEqual(main._prepare_webview_storage("writer"), target)
                copytree.assert_not_called()

    def test_taskbar_relaunch_labels_are_short_and_keep_app_window_titles(self):
        expected = {
            "writer": ("VNOffice.Writer", "Doc", "Doc"),
            "sheet": ("VNOffice.Sheet", "Sheet", "Sheet"),
            "slides": ("VNOffice.Slides", "Slide", "Slide"),
        }
        for app_kind, (app_user_model_id, display_name, title_prefix) in expected.items():
            with self.subTest(app_kind=app_kind):
                info = main._taskbar_relaunch_info(app_kind)
                self.assertIsNotNone(info)
                self.assertEqual(info["app_user_model_id"], app_user_model_id)
                self.assertEqual(info["display_name"], display_name)
                self.assertIn(f"--app={app_kind}", info["command"])
                self.assertEqual(title_prefix, main.APP_TITLES[app_kind])
        self.assertIsNone(main._taskbar_relaunch_info("suite"))

    def test_each_window_api_owns_document_state_and_shares_process_services(self):
        with tempfile.TemporaryDirectory() as temp_dir:
            reporter = object()
            updater = object()
            with patch.object(main, "_user_data_dir", return_value=Path(temp_dir)), \
                 patch.object(main, "_ERROR_REPORTER", reporter), \
                 patch.object(main, "_UPDATE_MANAGER", updater):
                first = main.VnOfficeApi("writer", r"C:\Docs\first.docx", 8123)
                second = main.VnOfficeApi("writer", r"C:\Docs\second.docx", 8123)

        first._current_file_path = r"C:\Docs\first-saved.docx"
        second._current_file_path = r"C:\Docs\second-saved.docx"
        first._sheet_open_sessions["first"] = {"source": "first"}
        self.assertNotEqual(first._autorecover_store.session_id, second._autorecover_store.session_id)
        self.assertNotEqual(first._current_file_path, second._current_file_path)
        self.assertEqual(second._sheet_open_sessions, {})
        self.assertIs(first._reporter, reporter)
        self.assertIs(second._reporter, reporter)
        self.assertIs(first._updater, updater)
        self.assertIs(second._updater, updater)

    def test_initial_file_is_consumed_once_through_existing_open_api(self):
        with tempfile.TemporaryDirectory() as temp_dir, \
             patch.object(main, "_user_data_dir", return_value=Path(temp_dir)):
            source_path = Path(temp_dir) / "Bao cao.xlsx"
            with zipfile.ZipFile(source_path, "w") as package:
                package.writestr("[Content_Types].xml", "<Types/>")
                package.writestr(
                    "_rels/.rels",
                    '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
                    '<Relationship Id="rId1" Target="xl/workbook.xml" Type="http://schemas.openxmlformats.org/'
                    'officeDocument/2006/relationships/officeDocument"/></Relationships>',
                )
                package.writestr(
                    "xl/workbook.xml",
                    '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"/>',
                )
            api = main.VnOfficeApi("sheet", str(source_path))
            converted = {"calls": 0}

            def fake_convert(src_path, target_ext, out_dir, app_kind=None):
                converted["calls"] += 1
                self.assertTrue(src_path.endswith("Bao cao.xlsx"))
                self.assertEqual((target_ext, app_kind), ("fods", "sheet"))
                output = Path(out_dir) / "Bao cao.fods"
                output.write_text("<office:document/>", encoding="utf-8")
                return str(output)

            with patch.object(main, "_run_soffice_convert", side_effect=fake_convert), \
                 patch.object(api, "_open_sheet_quick_view_if_enabled", return_value=False):
                result = api.open_document_dialog("sheet")

            self.assertEqual(result["status"], "ok")
            self.assertEqual(converted["calls"], 1)
            self.assertIsNone(api._initial_file)

    @unittest.skipUnless(sys.platform == "win32", "the desktop error dialog uses Windows MessageBoxW")
    def test_main_returns_exit_code_when_no_port_available(self):
        with tempfile.TemporaryDirectory() as temp_dir, \
             patch.object(main, "_user_data_dir", return_value=Path(temp_dir)), \
             patch.object(main, "_start_static_server", side_effect=RuntimeError(
            "Không tìm thấy cổng trống trong khoảng 8080–8099"
        )), patch("ctypes.windll.user32.MessageBoxW"):
            exit_code = main.main(["--app=writer"])

        self.assertEqual(exit_code, 3)


if __name__ == "__main__":
    unittest.main()
