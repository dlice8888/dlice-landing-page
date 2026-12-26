import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { ERP_PREVIEW_POSITIONS, getPreviewPosition } from "../../src/erp-workspace-preview.mjs";
import { ERP_PREVIEW_WORKSPACES } from "../../src/erp-workspace-preview-content.mjs";

const expected = {
  area_manager:"d263dc19-9370-4cfd-b0a2-8887921c38f1",
  branch_manager:"81c829ec-8f42-437e-9b55-7cb5c3ce3ca4",
  cashier:"8b537e68-5b3e-4072-9ce0-c482286ea531",
  customer_service:"d3f95e21-ec8e-4ab9-b87b-f01bcdc6e9c9",
  delivery_coordinator:"d8016401-5795-47ca-94ae-2c25c53f4722",
  finance_clerk:"6c727e47-3831-4f0d-ba44-680e78f914bf",
  finance_controller:"cc6510b2-6e49-4f17-b17e-742339fc2708",
  head_ops:"e80f841f-a7d5-4b88-82fe-a7dd21b53033",
  hr_manager:"2e77dc07-004d-4006-8f47-fdedeac93126",
  internal_auditor:"ae88d493-f07d-419a-8172-c5affa18ba83",
  inventory_controller:"a59c1f22-aacb-43dc-9a35-ca2c051ee59d",
  kitchen_lead:"eeea66d8-94c4-476d-ae56-cba24cc50080",
  kitchen_staff:"06d68e7e-ce0c-4658-bf7a-a54c19c72f2f",
  marketing:"07a7efd1-0e6e-452f-8719-79b6dc182145",
  owner:"5655a19d-7463-4389-a674-08043ef77e1b",
  procurement_officer:"9ea68386-53c1-4304-8f01-ac4c09534e7b",
  shift_lead:"038c6cb8-ca3e-4bd8-82a0-bbd9f09379db"
};

test("preview metadata exactly mirrors the 17 active Staging HR position IDs",()=>{
  assert.equal(ERP_PREVIEW_POSITIONS.length,17);
  assert.deepEqual(Object.fromEntries(ERP_PREVIEW_POSITIONS.map(p=>[p.code,p.id])),expected);
  assert.equal(new Set(ERP_PREVIEW_POSITIONS.map(p=>p.id)).size,17);
  assert.ok(ERP_PREVIEW_POSITIONS.every(p=>p.active===true&&p.label&&p.department&&Array.isArray(p.permissions)));
});

test("all position workspace routes resolve to one of the 21 synthetic fixtures",()=>{
  assert.equal(Object.keys(ERP_PREVIEW_WORKSPACES).length,21);
  for(const p of ERP_PREVIEW_POSITIONS){
    assert.ok(p.workspaces.includes("dashboard"),p.code+" must have a stable landing workspace");
    assert.equal(new Set(p.workspaces).size,p.workspaces.length,p.code+" must not repeat workspace routes");
    for(const key of p.workspaces)assert.ok(ERP_PREVIEW_WORKSPACES[key],p.code+" references missing fixture "+key);
  }
  for(const [key,fixture] of Object.entries(ERP_PREVIEW_WORKSPACES)){
    assert.ok(fixture.title&&fixture.description&&fixture.metrics.length>=3&&fixture.rows.length>=2,key+" fixture incomplete");
    assert.ok(fixture.metrics.flat().every(v=>typeof v==="string"),key+" preview metrics must remain display-only strings");
  }
  assert.equal(getPreviewPosition("unknown-position"),null);
});

test("ERP preview positions control only fixture navigation and never authorization",async()=>{
  const html=await readFile(new URL("../../erp.html",import.meta.url),"utf8");
  const preview=await readFile(new URL("../../src/erp-workspace-preview.mjs",import.meta.url),"utf8");
  assert.ok(html.includes('id="previewSwitcher"'));
  assert.ok(html.includes('id="previewWorkspacePanel"'));
  assert.ok(html.includes("function activatePreviewMode"));
  assert.ok(html.includes("profile={role:'preview',previewPosition:position.code,previewWorkspaces:position.workspaces,permissions:[]}"));
  assert.ok(html.includes("if(ERP_PREVIEW_ONLY)return (profile?.previewWorkspaces||[]).includes(item[0])"));
  assert.ok(html.includes("if(previewMode)return;"));
  assert.ok(html.includes("if(ERP_PREVIEW_ONLY)throw new Error('Mode pratinjau: API dan transaksi dinonaktifkan.')"));
  assert.ok(html.includes("picker.addEventListener('change',()=>selectPreviewPosition(picker.value))"));
  assert.ok(html.includes("DATA SINTETIS · BUKAN DATA LIVE"));
  assert.ok(preview.includes("Never use this module for production authorization"));
  assert.ok(!html.includes("getPreviewUiPermissions"));
  assert.ok(html.includes("const ERP_PREVIEW_ONLY=true"));
  assert.ok(!html.includes("createClient("));
  assert.ok(!html.includes("supabase.auth.getSession()"));
});

test("Landing, Login and ERP remain separate; Auth stays deferred from the preview",async()=>{
  const [landing,login,erp]=await Promise.all([
    readFile(new URL("../../index.html",import.meta.url),"utf8"),
    readFile(new URL("../../login.html",import.meta.url),"utf8"),
    readFile(new URL("../../erp.html",import.meta.url),"utf8")
  ]);
  assert.ok(landing.includes('href="login.html"'));
  assert.ok(!landing.includes('href="admin.html#login"'));
  assert.ok(login.includes("AUTH BELUM DIAKTIFKAN"));
  assert.ok(login.includes('href="erp.html"'));
  assert.ok(login.includes('href="index.html"'));
  assert.ok(!/type="password"|type="email"|<form/i.test(login));
  assert.ok(!erp.includes('id="loginForm"'));
  assert.ok(!/id="(?:loginEmail|loginPassword)"|id="loginForm"/i.test(erp));
  assert.ok(erp.includes('href="login.html"'));
  assert.ok(!erp.includes("supabase.auth.getSession()"));
});

test("preview selector and shell have responsive, non-overlapping layout safeguards",async()=>{
  const html=await readFile(new URL("../../erp.html",import.meta.url),"utf8");
  for(const rule of [
    ".preview-switcher:focus-within select{outline:3px",
    ".app{grid-template-columns:minmax(184px,230px) minmax(0,1fr)",
    ".sidebar{align-self:start;max-height:calc(100dvh - 112px);overflow:auto",
    ".tablewrap{width:100%;overflow-x:auto",
    "@media(max-width:1050px)",
    "@media(max-width:760px)",
    "@media(max-width:520px)",
    "body{overflow-x:clip}",
    ".mobilebar{position:relative;top:auto"
  ])assert.ok(html.includes(rule),"missing responsive safeguard: "+rule);
});

test("Reseller navigation is limited to Owner or a server-authorized reseller tenant",async()=>{
  const [html,edge]=await Promise.all([
    readFile(new URL("../../erp.html",import.meta.url),"utf8"),
    readFile(new URL("../../supabase/functions/dlice-orders/index.ts",import.meta.url),"utf8")
  ]);
  assert.ok(html.includes("profile={...profile,resellerWorkspaceAllowed:d.resellerWorkspaceAllowed===true};buildNav()"));
  assert.ok(html.includes("if(ERP_PREVIEW_ONLY)return (profile?.previewWorkspaces||[]).includes(item[0])"));
  assert.ok(html.includes("if(profile?.resellerWorkspaceAllowed===true)return item[0]==='resellerOrders'"));
  assert.ok(html.includes("if(item[0]==='resellerOrders')return isOwner()"));
  assert.ok(edge.includes("if(!isOwner&&ids.length)"));
  assert.ok(edge.includes('eq("account_type","reseller")'));
  assert.ok(edge.includes("resellerWorkspaceAllowed},200,origin"));
});
