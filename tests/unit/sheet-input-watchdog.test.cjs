const assert = require("node:assert/strict");
const fs = require("node:fs");
const vm = require("node:vm");
const source = fs.readFileSync("apps/sheet/input-watchdog.js", "utf8");

function run(search) {
  let tick, now = 0;
  const sent = [];
  class Target extends EventTarget {}
  const context = { EventTarget: Target, URLSearchParams, location: { search },
    performance: { now: () => now }, console: { info() {}, warn() {} },
    setInterval: fn => { tick = fn; }, window: { pywebview: { api: {
      report_input_watchdog: record => sent.push(record)
    } } } };
  vm.runInNewContext(source, context);
  return { Target, sent, tick: () => tick(), setNow: value => { now = value; }, hasTimer: () => !!tick };
}
const off = run("");
assert.equal(off.hasTimer(), false);
const on = run("?inputWatchdog=1");
const target = new on.Target();
let calls = 0;
function handler() { calls++; on.setNow(25); }
target.addEventListener("click", handler);
target.dispatchEvent(new Event("click"));
target.removeEventListener("click", handler);
target.dispatchEvent(new Event("click"));
assert.equal(calls, 1);
assert.equal(on.sent[0].kind, "handler_start");
assert.match(on.sent[0].event.registrationStack, /Handler registered/);
on.setNow(450);
on.tick();
assert.equal(on.sent[1].kind, "main_thread_stall");
assert.equal(on.sent[1].handlers[0].elapsedMs, 25);
console.log("PASS sheet input watchdog opt-in, listener removal, timing and stall");
