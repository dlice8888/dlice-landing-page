import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const edge = readFileSync(new URL("../../supabase/functions/dlice-orders/index.ts", import.meta.url), "utf8");

test("integration API never returns raw config or secret_reference", () => {
  assert.match(edge, /const integrations=\(data\|\|\[\]\)\.map\(\(\{config,\.\.\.row\}\)=>\(\{\.\.\.row,has_config:/);
  assert.match(edge, /select\("id,tenant_id,provider,display_name,status,updated_at"\)\.single\(\)/);
  assert.match(edge, /connection:\{\.\.\.connection,has_config:/);
  assert.doesNotMatch(edge, /return json\(\{integrations:data\|\|\[\]\}/);
});
