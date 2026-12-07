"""Startup-grace fencing for a single-instance owner that froze before its GUI loop.

Regression guard for the "tắt hẳn mở lại không được" black hole: when the first
launch wedged during startup (WebView2/soffice never reached pywebview's GUI
loop, so ``_INSTANCE_DISPATCH_READY`` stayed clear), the owner's IPC callbacks
used to answer *accepted/alive* forever. Every relaunch forwarded to that dead
instance, was told "accepted", and exited — the app could not be reopened at all.

These tests pin the fix: past the startup grace window the owner's callbacks
report not-accepted / unresponsive, so a relaunch falls through to
``take_over_unresponsive`` and actually opens.
"""

import importlib.util
import tempfile
import time
import unittest
from contextlib import contextmanager
from pathlib import Path

import main

_SI_PATH = Path(__file__).resolve().parents[1] / "platform" / "single_instance.py"
_SI_SPEC = importlib.util.spec_from_file_location("vno_single_instance_grace_tests", _SI_PATH)
single_instance = importlib.util.module_from_spec(_SI_SPEC)
_SI_SPEC.loader.exec_module(single_instance)


class StartupGraceTests(unittest.TestCase):
    @contextmanager
    def _isolated_instance_state(self, *, grace=30.0):
        """Save/restore main's single-instance module state and drain its queue."""
        saved_start = main._INSTANCE_STARTUP_MONOTONIC
        saved_grace = main._INSTANCE_STARTUP_GRACE_SECONDS
        saved_ready = main._INSTANCE_DISPATCH_READY.is_set()
        saved_stop = main._INSTANCE_DISPATCH_STOP.is_set()
        main._INSTANCE_STARTUP_GRACE_SECONDS = grace
        main._INSTANCE_DISPATCH_STOP.clear()
        try:
            yield
        finally:
            main._INSTANCE_STARTUP_MONOTONIC = saved_start
            main._INSTANCE_STARTUP_GRACE_SECONDS = saved_grace
            main._INSTANCE_DISPATCH_READY.set() if saved_ready else main._INSTANCE_DISPATCH_READY.clear()
            main._INSTANCE_DISPATCH_STOP.set() if saved_stop else main._INSTANCE_DISPATCH_STOP.clear()
            # Drain any requests queued by the within-grace optimistic path so the
            # shared module queue cannot leak into another test.
            try:
                while True:
                    main._INSTANCE_LAUNCH_QUEUE.get_nowait()
            except Exception:
                pass

    def test_grace_not_expired_when_start_timestamp_unset(self):
        with self._isolated_instance_state():
            main._INSTANCE_STARTUP_MONOTONIC = None
            self.assertFalse(main._instance_startup_grace_expired())

    def test_starting_owner_accepts_within_grace(self):
        with self._isolated_instance_state(grace=30.0):
            main._INSTANCE_STARTUP_MONOTONIC = time.monotonic()  # just started
            main._INSTANCE_DISPATCH_READY.clear()
            self.assertFalse(main._instance_startup_grace_expired())
            # A brief init delay must not bounce a relaunch.
            self.assertTrue(main._ping_single_instance_router())
            self.assertTrue(
                main._queue_single_instance_request({"app_kind": "writer", "path": None})
            )

    def test_frozen_owner_reports_unresponsive_after_grace(self):
        with self._isolated_instance_state(grace=30.0):
            main._INSTANCE_STARTUP_MONOTONIC = time.monotonic() - 10_000  # grace long past
            main._INSTANCE_DISPATCH_READY.clear()
            self.assertTrue(main._instance_startup_grace_expired())
            self.assertFalse(main._ping_single_instance_router())
            self.assertFalse(
                main._queue_single_instance_request({"app_kind": "writer", "path": None})
            )
            # Nothing should have been queued on the not-accepted path.
            self.assertTrue(main._INSTANCE_LAUNCH_QUEUE.empty())

    def test_ready_owner_still_uses_live_router(self):
        # Once the GUI loop is live the grace window is irrelevant; the request
        # is routed through the real dispatch queue (no dispatcher here, so the
        # 0.6s wait times out and returns False — proving we did not short-circuit
        # to the optimistic startup path).
        with self._isolated_instance_state(grace=30.0):
            main._INSTANCE_STARTUP_MONOTONIC = time.monotonic() - 10_000
            main._INSTANCE_DISPATCH_READY.set()
            self.assertFalse(
                main._queue_single_instance_request({"app_kind": "writer", "path": None})
            )

    def test_frozen_startup_does_not_blackhole_relaunch(self):
        """End-to-end: a frozen owner lets the relaunch take over its endpoint."""
        with tempfile.TemporaryDirectory() as temp_dir, self._isolated_instance_state(grace=30.0):
            # Simulate a startup that wedged before the GUI loop and whose grace
            # has elapsed, wired with main.py's real IPC callbacks.
            main._INSTANCE_DISPATCH_READY.clear()
            main._INSTANCE_STARTUP_MONOTONIC = time.monotonic() - 10_000
            owner = single_instance.SingleInstanceServer(
                "writer",
                temp_dir,
                main._queue_single_instance_request,
                on_ping=main._ping_single_instance_router,
            )
            owner.start()
            replacement = single_instance.SingleInstanceServer("writer", temp_dir, lambda _r: None)
            try:
                # The frozen owner must refuse the forwarded open (no black hole).
                routed = single_instance.forward_launch_request(
                    temp_dir, "writer", r"C:\Docs\relaunch.docx", timeout=1
                )
                self.assertIsNotNone(routed)
                self.assertFalse(routed["accepted"])
                # ...and report unresponsive to a ping, so takeover is permitted.
                pinged = single_instance.forward_launch_request(
                    temp_dir, "writer", None, ping=True, timeout=1
                )
                self.assertFalse(pinged["accepted"])
                # The relaunch cannot grab the held lock, so it takes over the
                # stale endpoint and becomes the live owner — the app reopens.
                with self.assertRaises(single_instance.InstanceAlreadyRunning):
                    replacement.start()
                self.assertTrue(replacement.take_over_unresponsive(timeout=0.5))
                self.assertNotEqual(replacement.session_id, owner.session_id)
            finally:
                replacement.stop()
                owner.stop()


if __name__ == "__main__":
    unittest.main()
