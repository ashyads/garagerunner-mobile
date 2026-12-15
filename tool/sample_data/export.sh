#!/usr/bin/env bash
# Re-exports the GarageRunner dashboard's sample data (src/data/*.ts) to
# assets/data/garage_sample.json, so the app shows the same records as the
# web dashboard. Needs Node 22+ (runs TypeScript directly).
#
#   bash tool/sample_data/export.sh [path/to/garagerunner-dashboard]
set -euo pipefail
DASH="${1:-../garagerunner-dashboard}"
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
mkdir -p "$WORK/data"
cp "$DASH"/src/data/*.ts "$WORK/data/"
cd "$WORK/data"
# Make the modules runnable by Node: explicit .ts imports, no React, no aliases.
sed -i -E 's#from "\./([a-zA-Z]+)"#from "./\1.ts"#; s#from "@/data/([a-zA-Z]+)"#from "./\1.ts"#; s#from "@/config/navigation"#from "./nav_stub.ts"#; s#import \{ useSyncExternalStore \} from "react";#const useSyncExternalStore = (..._a: any[]) => null;#; s#^import type .*VehicleBodyPicker.*#type BodyType = string;#' *.ts
echo 'export const WORKSPACE = { name: "Auto Procure", brand: "Exclusive Car Care", owner: "Bhupinder Singh", phone: "+91 83858 58885", email: "autoprocure@gmail.com" };' > nav_stub.ts
cp "$HERE/dump.ts" "$WORK/dump.ts"
cd "$WORK"
node --no-warnings dump.ts > "$WORK/out.json"
node -e "const fs=require('fs'); fs.writeFileSync(process.argv[1], JSON.stringify(JSON.parse(fs.readFileSync(process.argv[2],'utf8'))))" "$ROOT/assets/data/garage_sample.json" "$WORK/out.json"
echo "Wrote assets/data/garage_sample.json"
