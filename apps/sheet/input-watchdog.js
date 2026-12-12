/* Opt-in diagnostic; loaded before application listeners are registered. */
(() => {
  if (new URLSearchParams(location.search).get("inputWatchdog") !== "1") return;
  const types = new Set(["mousedown", "mouseup", "mousemove", "mouseenter", "mouseleave", "pointerdown", "pointerup", "pointermove", "pointercancel", "click", "dblclick", "contextmenu", "wheel", "scroll"]);
  const add = EventTarget.prototype.addEventListener;
  const remove = EventTarget.prototype.removeEventListener;
  const wrappers = new WeakMap();
  let lastEvent = null;
  let pending = [];
  const send = record => {
    const api = window.pywebview?.api;
    if (!api?.report_input_watchdog) return;
    try { Promise.resolve(api.report_input_watchdog(record)).catch(() => {}); } catch (_) { /* diagnostic only */ }
  };
  EventTarget.prototype.addEventListener = function(type, listener, options) {
    if (!types.has(type) || !listener || (typeof listener !== "function" && typeof listener.handleEvent !== "function"))
      return add.call(this, type, listener, options);
    let byType = wrappers.get(listener);
    if (!byType) wrappers.set(listener, byType = new Map());
    const key = `${type}:${typeof options === "boolean" ? options : !!options?.capture}`;
    let wrapped = byType.get(key);
    if (!wrapped) {
      const registrationStack = new Error("Handler registered").stack;
      wrapped = function(event) {
        const start = performance.now();
        const info = { type, trusted: event.isTrusted, handler: listener.name || listener.handleEvent?.name || "anonymous", registrationStack };
        lastEvent = info;
        console.info("[VNO Input Watchdog] handler start", info);
        send({ kind: "handler_start", event: info, timestamp: Date.now() });
        try { return typeof listener === "function" ? listener.call(this, event) : listener.handleEvent(event); }
        finally {
          const elapsedMs = performance.now() - start;
          const entry = { ...info, elapsedMs: Math.round(elapsedMs * 100) / 100 };
          pending.push(entry);
          console.info("[VNO Input Watchdog] handler", entry);
        }
      };
      byType.set(key, wrapped);
    }
    return add.call(this, type, wrapped, options);
  };
  EventTarget.prototype.removeEventListener = function(type, listener, options) {
    const key = `${type}:${typeof options === "boolean" ? options : !!options?.capture}`;
    return remove.call(this, type, wrappers.get(listener)?.get(key) || listener, options);
  };
  let previous = performance.now();
  setInterval(() => {
    const now = performance.now();
    const gap = now - previous;
    previous = now;
    const handlers = pending;
    pending = [];
    const record = { kind: gap > 300 ? "main_thread_stall" : (handlers.length ? "handlers" : "heartbeat"), gapMs: Math.round(gap), event: lastEvent, handlers, timestamp: Date.now() };
    if (gap > 300) console.warn("[VNO Input Watchdog] main thread stall", record);
    send(record);
  }, 100);
})();
