import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const ui = await readFile(new URL("../../erp.html", import.meta.url), "utf8");

test("POS split-tender UI remains disabled until provider verification is certified", () => {
  assert.match(ui, /id="posUseSplitTender" disabled/);
  assert.match(ui, /id="posTender1Method"[^>]*>.*?value="qris" disabled/s);
  assert.match(ui, /id="posTender2Method"[^>]*>.*?value="card" disabled/s);
});
