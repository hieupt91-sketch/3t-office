import faulthandler, logging, os, sys, threading, time
if "pythonw" in sys.executable.lower():
    out = open("C:/stk/%d.txt" % os.getpid(), "w", encoding="utf-8", buffering=1)
    faulthandler.dump_traceback_later(60, file=out)
    t0 = time.time()
    out.write(f"stdout={sys.stdout!r} stderr={sys.stderr!r}\n")
    WATCH = {"_open_document_dialog_impl", "_try_sheet_engine_open", "_invoke_reported_api", "open_document_dialog",
             "_notify_sheet_open_progress", "_run_soffice_convert", "_sheet_engine_save_ready"}
    def trace(frame, event, arg):
        code = frame.f_code
        name = code.co_filename.replace("\\", "/")
        ooxml = "/platform/ooxml/" in name
        if event == "call":
            if not ("/app/" in name or "webview" in name):
                return None
            if (ooxml and not code.co_name.startswith("<") and code.co_name not in ("_column_letter", "read_responses")) or code.co_name in WATCH:
                out.write(f"{time.time()-t0:.2f} {threading.get_ident()} > {code.co_name}\n")
            elif not ("main.py" in name or "webview" in name):
                return None
            frame.f_trace_lines = False
            return trace
        if event == "exception":
            out.write(f"{time.time()-t0:.2f} {threading.get_ident()} ! {code.co_name}:{frame.f_lineno} {arg[0].__name__}: {str(arg[1])[:200]}\n")
        elif event == "return" and (code.co_name in WATCH or (ooxml and not code.co_name.startswith("_col"))):
            out.write(f"{time.time()-t0:.2f} {threading.get_ident()} < {code.co_name}:{frame.f_lineno}\n")
        return trace
    threading.settrace(trace)
