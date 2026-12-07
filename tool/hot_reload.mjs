// Trigger a hot reload (or restart) in a running `flutter run` session,
// the same as pressing `r` (or `R`) in its terminal.
//
// usage: node tool/hot_reload.mjs <vm-service-ws-url> [--restart]
//   e.g. node tool/hot_reload.mjs ws://127.0.0.1:63759/abc=/ws
// The URL is printed by `flutter run` ("Dart VM Service ... available at").
const [url, flag] = process.argv.slice(2);
if (!url) {
  console.error("usage: node tool/hot_reload.mjs <ws-url> [--restart]");
  process.exit(2);
}
const wsUrl = url.startsWith("http") ? url.replace(/^http/, "ws").replace(/\/?$/, "/ws") : url;
const service = flag === "--restart" ? "hotRestart" : "reloadSources";

const ws = new WebSocket(wsUrl);
let id = 0;
const pending = new Map();
const call = (method, params = {}) =>
  new Promise((resolve, reject) => {
    const n = String(++id);
    pending.set(n, { resolve, reject });
    ws.send(JSON.stringify({ jsonrpc: "2.0", id: n, method, params }));
  });

const registered = new Map();
ws.onmessage = (ev) => {
  const msg = JSON.parse(ev.data);
  if (msg.method === "streamNotify" && msg.params.event.kind === "ServiceRegistered") {
    registered.set(msg.params.event.service, msg.params.event.method);
  }
  const p = msg.id && pending.get(msg.id);
  if (p) {
    pending.delete(msg.id);
    msg.error ? p.reject(new Error(JSON.stringify(msg.error))) : p.resolve(msg.result);
  }
};

ws.onopen = async () => {
  try {
    // flutter_tools registers its reload/restart handlers on the Service stream.
    await call("streamListen", { streamId: "Service" });
    await new Promise((r) => setTimeout(r, 300));
    const method = registered.get(service);
    if (!method) throw new Error(`${service} is not registered; is \`flutter run\` attached?`);
    const vm = await call("getVM");
    const isolateId = vm.isolates[0].id;
    const t = Date.now();
    const res = await call(method, { isolateId });
    console.log(`${service} done in ${Date.now() - t} ms`, JSON.stringify(res));
    ws.close();
  } catch (e) {
    console.error(String(e));
    process.exit(1);
  }
};
ws.onerror = (e) => {
  console.error("cannot connect:", e.message ?? e);
  process.exit(1);
};
