"""GUI-loop stall watchdog: surface a silent "process alive but no window" startup.

Companion to ``test_single_instance_startup_grace``. The grace fencing lets a relaunch
take over a frozen owner; this watchdog makes the *first* stalled launch visible instead
of leaving the user staring at nothing. It must: fire exactly once when the GUI loop
never comes up, stay quiet when it comes up in time, be disablable, and never raise.

The native message box lives in ``_notify_startup_stall`` and is monkeypatched out here
so the suite never pops a modal dialog.
"""

import threading
import time
import unittest
from contextlib import contextmanager

import main


class RunGuiLoopWatchdogTests(unittest.TestCase):
    def test_returns_false_and_stays_quiet_when_loop_comes_up(self):
        event = threading.Event()
        event.set()  # GUI loop already live
        calls = []
        stalled = main._run_gui_loop_watchdog(event, 5.0, lambda: calls.append(1))
        self.assertFalse(stalled)
        self.assertEqual(calls, [])

    def test_fires_on_timeout_exactly_once_when_loop_never_arrives(self):
        event = threading.Event()  # never set
        calls = []
        start = time.monotonic()
        stalled = main._run_gui_loop_watchdog(event, 0.05, lambda: calls.append(1))
        waited = time.monotonic() - start
        self.assertTrue(stalled)
        self.assertEqual(calls, [1])
        self.assertGreaterEqual(waited, 0.05)

    def test_event_set_during_wait_wins_the_race(self):
        event = threading.Event()
        calls = []

        def _set_soon():
            time.sleep(0.02)
            event.set()

        setter = threading.Thread(target=_set_soon, daemon=True)
        setter.start()
        stalled = main._run_gui_loop_watchdog(event, 5.0, lambda: calls.append(1))
        setter.join(timeout=1.0)
        self.assertFalse(stalled)
        self.assertEqual(calls, [])

    def test_disabled_when_timeout_not_positive(self):
        event = threading.Event()  # never set
        calls = []
        self.assertFalse(main._run_gui_loop_watchdog(event, 0.0, lambda: calls.append(1)))
        self.assertFalse(main._run_gui_loop_watchdog(event, -1.0, lambda: calls.append(1)))
        self.assertEqual(calls, [])

    def test_timeout_callback_exception_is_swallowed(self):
        event = threading.Event()  # never set

        def _boom():
            raise RuntimeError("diagnostic sink blew up")

        # Must still report the stall and must not propagate the error.
        self.assertTrue(main._run_gui_loop_watchdog(event, 0.02, _boom))


class ArmGuiLoopWatchdogTests(unittest.TestCase):
    @contextmanager
    def _isolated(self, *, watchdog_seconds):
        saved_secs = main._STARTUP_WATCHDOG_SECONDS
        saved_ready = main._INSTANCE_DISPATCH_READY.is_set()
        saved_notify = main._notify_startup_stall
        main._STARTUP_WATCHDOG_SECONDS = watchdog_seconds
        main._INSTANCE_DISPATCH_READY.clear()
        try:
            yield
        finally:
            main._STARTUP_WATCHDOG_SECONDS = saved_secs
            main._notify_startup_stall = saved_notify
            if saved_ready:
                main._INSTANCE_DISPATCH_READY.set()
            else:
                main._INSTANCE_DISPATCH_READY.clear()

    def test_disabled_returns_no_thread(self):
        with self._isolated(watchdog_seconds=0.0):
            self.assertIsNone(main._arm_gui_loop_watchdog("writer"))

    def test_stall_writes_trace_and_notifies_without_native_dialog(self):
        notified = []
        with self._isolated(watchdog_seconds=0.05):
            # Replace the real native message box so the test never pops a modal.
            main._notify_startup_stall = lambda app, timeout: notified.append((app, timeout))
            traced = []
            saved_trace = main._startup_trace
            main._startup_trace = lambda stage, **f: traced.append((stage, f))
            try:
                thread = main._arm_gui_loop_watchdog("writer")
                self.assertIsNotNone(thread)
                thread.join(timeout=2.0)
                self.assertFalse(thread.is_alive())
            finally:
                main._startup_trace = saved_trace
            self.assertEqual(notified, [("writer", 0.05)])
            self.assertIn("gui_loop_watchdog_timeout", [stage for stage, _ in traced])

    def test_no_notify_when_loop_comes_up_in_time(self):
        notified = []
        with self._isolated(watchdog_seconds=5.0):
            main._notify_startup_stall = lambda app, timeout: notified.append((app, timeout))
            thread = main._arm_gui_loop_watchdog("sheet")
            self.assertIsNotNone(thread)
            # Simulate the GUI loop coming up right away.
            main._INSTANCE_DISPATCH_READY.set()
            thread.join(timeout=2.0)
            self.assertFalse(thread.is_alive())
            self.assertEqual(notified, [])


if __name__ == "__main__":
    unittest.main()
