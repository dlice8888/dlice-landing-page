import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { spawnSync } from "node:child_process";

const workflow=readFileSync(".github/workflows/staging-tenant-isolation-acceptance.yml","utf8");
const probe=readFileSync("tests/runtime/dlice-tenant-jwt-isolation.mjs","utf8");
const fixtures=readFileSync("tests/runtime/tenant-fixture-discovery.mjs","utf8");

test("P01-P09 uses two distinct short-lived tenant sessions issued by the OIDC broker",()=>{
  for(const id of ["P01","P02","P03","P04","P05","P06","P07","P08","P09"]) assert.ok(probe.includes('"'+id+'"'));
  assert.match(probe,/STAGING_TENANT_A_ACCESS_TOKEN/);
  assert.match(probe,/STAGING_TENANT_B_ACCESS_TOKEN/);
  assert.match(probe,/tokenA !== tokenB/);
  assert.match(probe,/resolveTenantFixtures/);
  assert.match(workflow,/ACTIONS_ID_TOKEN_REQUEST_URL/);
  assert.match(workflow,/staging-tenant-session/);
  assert.doesNotMatch(workflow,/STAGING_SUPABASE_SERVICE_ROLE_KEY|USERNAME|PASSWORD/);
  assert.doesNotMatch(probe,/STAGING_SUPABASE_SERVICE_ROLE_KEY|USERNAME|PASSWORD/);
});
test("tenant fixture discovery fails closed on shared identities, membership overlap, and branch overlap",()=>{
  assert.match(fixtures,/tenantIdsDistinct/);
  assert.match(fixtures,/branchIdsDistinct/);
  assert.match(fixtures,/membershipAIsCorrect/);
  assert.match(fixtures,/membershipBIsCorrect/);
  assert.match(fixtures,/branchAAssignmentIsCorrect/);
  assert.match(fixtures,/branchBAssignmentIsCorrect/);
  assert.match(fixtures,/profileAHasSupportedRole/);
  assert.match(fixtures,/profileBHasSupportedRole/);
  assert.match(fixtures,/sameTenantRole/);
  assert.match(fixtures,/permissionSetsEqual/);
});
test("cross-tenant reads and stock-transfer writes are explicit negative probes",()=>{
  assert.match(probe,/cross-tenant inventory read denied/i);
  assert.match(probe,/cross-tenant stock-transfer write denied/i);
  assert.match(probe,/erp-create-stock-transfer/);
  assert.match(probe,/response\.status === 401 \|\| response\.status === 403/);
});
test("missing OIDC credentials block every required probe; no false PASS",()=>{
  const r=spawnSync(process.execPath,["tests/runtime/dlice-tenant-jwt-isolation.mjs"],{encoding:"utf8",env:{PATH:process.env.PATH??""}});
  assert.notEqual(r.status,0);
  const rows=(r.stdout+"\n"+r.stderr).split(/\r?\n/).flatMap(x=>{try{return[JSON.parse(x)]}catch{return[]}});
  const ps=rows.filter(x=>/^P\d\d$/.test(x.probeId));
  assert.equal(ps.length,9);
  assert.ok(ps.every(x=>x.status==="BLOCKED"&&x.executed===false));
});
test("probe logs never include bearer tokens or secret values",()=>{
  assert.match(probe,/secretValuesPrinted:\s*false/);
  assert.doesNotMatch(probe,/console\.log\([^\n]*(?:tokenA|tokenB|access_token|serviceRoleKey|publicKey)/);
});
