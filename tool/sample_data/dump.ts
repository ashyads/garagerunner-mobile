// Prints every non-function export of the dashboard data modules as JSON.
// Used by export.sh; see there.
const mods = ["business","checkout","customers","inventory","jobCards","payments","procurement","referrals","returns","staff","vehicleModels","workshop","attendance"];
const out: Record<string, any> = {};
for (const m of mods) {
  const mod = await import(`./data/${m}.ts`);
  out[m] = {};
  for (const [k, v] of Object.entries(mod)) if (typeof v !== "function") out[m][k] = v;
}
console.log(JSON.stringify(out, (k, v) => v instanceof RegExp ? v.source : v, 1));
