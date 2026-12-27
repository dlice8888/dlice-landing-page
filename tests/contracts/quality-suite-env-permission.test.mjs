import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import test from "node:test";

const qualitySuite = await readFile(
  new URL("../../.github/actions/quality-suite/action.yml", import.meta.url),
  "utf8",
);

test("retired Midtrans payment endpoint contract runs with least-privilege env access", () => {
  assert.match(
    qualitySuite,
    /deno test --allow-env=DLICE_ALLOWED_ORIGINS supabase\/functions\/pos-midtrans-payment\/index_test\.ts/,
  );
  assert.doesNotMatch(qualitySuite, /deno test --allow-all/);
});
