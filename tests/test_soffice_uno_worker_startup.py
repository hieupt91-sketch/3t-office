import importlib.util
import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch


WORKER_PATH = (
    Path(__file__).resolve().parents[1]
    / "adapters"
    / "libreoffice"
    / "common"
    / "soffice_uno_worker.py"
)
SPEC = importlib.util.spec_from_file_location("vno_soffice_uno_worker_test", WORKER_PATH)
WORKER = importlib.util.module_from_spec(SPEC)
assert SPEC.loader is not None
SPEC.loader.exec_module(WORKER)


class _Process:
    @staticmethod
    def poll():
        return None


class _Resolver:
    def __init__(self):
        self.calls = 0

    def resolve(self, _url):
        self.calls += 1
        if self.calls < 3:
            raise RuntimeError("not ready")
        return "context"


class _ServiceManager:
    def __init__(self, resolver):
        self.resolver = resolver

    def createInstanceWithContext(self, _name, _context):
        return self.resolver


class _Uno:
    def __init__(self, resolver):
        self.context = type("Context", (), {"ServiceManager": _ServiceManager(resolver)})()

    def getComponentContext(self):
        return self.context


class SofficeUnoWorkerStartupTest(unittest.TestCase):
    def test_connect_polls_at_twenty_milliseconds_and_reports_attempts(self):
        resolver = _Resolver()
        with patch.object(WORKER.time, "sleep") as sleep:
            context, attempts = WORKER._connect(_Uno(resolver), "test-pipe", _Process())
        self.assertEqual("context", context)
        self.assertEqual(3, attempts)
        self.assertEqual([unittest.mock.call(0.02), unittest.mock.call(0.02)], sleep.call_args_list)

    def test_creation_flags_include_supported_windows_flags(self):
        expected = (
            getattr(subprocess, "CREATE_NO_WINDOW", 0)
            | getattr(subprocess, "ABOVE_NORMAL_PRIORITY_CLASS", 0)
        )
        self.assertEqual(expected, WORKER._soffice_creation_flags())


class PrivateSourceTests(unittest.TestCase):
    """Windows: LibreOffice giữ tệp đã mở, nên chỉ được cho nó đọc bản sao."""

    class _Uno:
        @staticmethod
        def systemPathToFileUrl(path):
            return path

    class _Property:
        pass

    def convert(self, folder, private):
        source = Path(folder) / "Bảng lương.xlsx"
        source.write_bytes(b"noi dung")
        output = Path(folder) / "ra.fods"
        opened = []

        class Document:
            def storeToURL(self, url, _properties):
                Path(url).write_bytes(b"ra")

            def dispose(self):
                pass

        class Desktop:
            def loadComponentFromURL(self, url, *_rest):
                opened.append((url, Path(url).read_bytes()))
                return Document()

        with patch.object(WORKER, "_needs_private_source", return_value=private):
            result = WORKER._convert(Desktop(), self._Uno, self._Property, {
                "source_path": str(source), "output_path": str(output),
            })
        self.assertTrue(result["ok"])
        return source, opened[0]

    def test_windows_opens_a_copy_with_the_same_name_and_removes_it(self):
        with tempfile.TemporaryDirectory() as folder:
            source, (url, content) = self.convert(folder, True)
            self.assertNotEqual(url, str(source.resolve()))
            self.assertEqual((Path(url).name, content), (source.name, b"noi dung"))
            WORKER._sweep_private_sources()
            self.assertFalse(Path(url).exists())
            self.assertTrue(source.exists())
            self.assertEqual(WORKER._PRIVATE_SOURCE_DIRS, [])

    def test_other_systems_open_the_file_itself(self):
        with tempfile.TemporaryDirectory() as folder:
            source, (url, _content) = self.convert(folder, False)
            self.assertEqual(url, str(source.resolve()))


if __name__ == "__main__":
    unittest.main()
