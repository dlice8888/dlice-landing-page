import { spawnSync } from "node:child_process";
const result = spawnSync(process.execPath, [
  "--test",
  "tests/contracts/midtrans-provider.test.mjs",
  "tests/simulation/midtrans-pos-finance-e6.simulation.mjs",
], { stdio: "inherit" });
if (result.error) throw result.error;
process.exit(result.status ?? 1);
