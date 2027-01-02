import faulthandler, os, subprocess, sys, threading, time
from pathlib import Path
out = open(sys.argv[2], "w", encoding="utf-8", buffering=1)
faulthandler.dump_traceback_later(25, repeat=False, file=out)
sys.stdout = out
os.environ["VNO_PERF_DEBUG"] = "1"
root = sys.argv[3]
sys.path[:0] = [root, str(Path(__file__).resolve().parent)]
import app_bridge
app_bridge.install_fake_webview()
import main
main._create_file_dialog = lambda *a, **k: [sys.argv[1]]
api = main.VnOfficeApi(app_kind="sheet")
started = time.time()
def go():
    r = api.open_document_dialog("sheet")
    print("XONG", time.time() - started, list(r), r.get("status"))
t = threading.Thread(target=go, daemon=True); t.start(); t.join(40)
print("còn chạy" if t.is_alive() else "hết", flush=True)
os._exit(0)
