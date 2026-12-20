import test from "node:test";
import assert from "node:assert/strict";
import { existsSync, readFileSync, readdirSync } from "node:fs";

const migrations = "supabase/migrations";
const archive = "docs/migration-source-archive/20261220";
const canonical = [
  "20261219190557_pos_owner_price_policy_snapshot.sql",
  "20261219190606_reseller_catalog_owner_mapping.sql",
  "20261219190649_reseller_catalog_owner_mapping.sql",
];
const retiredCandidates = [
  "20261219192000_pos_owner_price_policy_snapshot.sql",
  "20261219193000_reseller_catalog_owner_mapping.sql",
];

test("applied owner pricing and reseller mapping versions have canonical source files", () => {
  const names = new Set(readdirSync(migrations));
  for (const name of canonical) assert.ok(names.has(name), `missing applied source: ${name}`);
  for (const name of retiredCandidates) assert.ok(!names.has(name), `candidate timestamp must not remain executable: ${name}`);
  const versions = readdirSync(migrations)
    .filter((name) => name.endsWith(".sql"))
    .map((name) => name.slice(0, 14));
  assert.equal(new Set(versions).size, versions.length, "active migration version prefixes must be unique");
});

test("retired candidate SQL is archived byte-for-byte and maps to applied canonical bodies", () => {
  for (const name of retiredCandidates) {
    assert.ok(existsSync(`${archive}/${name}`), `missing archived candidate: ${name}`);
  }
  const price = readFileSync(`${migrations}/${canonical[0]}`, "utf8");
  const priceArchive = readFileSync(`${archive}/${retiredCandidates[0]}`, "utf8");
  const resellerA = readFileSync(`${migrations}/${canonical[1]}`, "utf8");
  const resellerB = readFileSync(`${migrations}/${canonical[2]}`, "utf8");
  const resellerArchive = readFileSync(`${archive}/${retiredCandidates[1]}`, "utf8");
  assert.equal(priceArchive, price);
  assert.equal(resellerArchive, resellerA);
  assert.equal(resellerA, resellerB, "both applied reseller history versions intentionally share identical SQL");
});
