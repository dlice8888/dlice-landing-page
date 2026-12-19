#!/usr/bin/env node
/**
 * Positive-path staging E2E for production raw-material issue -> finished goods -> POS -> KDS -> report.
 * Uses only an existing Owner-approved non-QA product, effective Standard price policy,
 * approved recipe scope and enabled Finished Goods policy. It never creates Owner approvals.
 */
import assert from "node:assert/strict";
import { mkdir, writeFile } from "node:fs/promises";
import { revokeLocalSession, tokenForExistingUser } from "../runtime/staging-passwordless-auth.mjs";
import { serviceRoleHeaders } from "../runtime/supabase-api-key.mjs";

const required = [
  "STAGING_SUPABASE_URL",
  "STAGING_SUPABASE_PUBLIC_KEY",
  "STAGING_SUPABASE_SERVICE_ROLE_KEY",
  "STAGING_CASHIER_USER_ID",
  "STAGING_OWNER_USER_ID",
];
const missing = required.filter((key) => !process.env[key]);
if (missing.length) {
  console.error("BLOCKED: missing required staging variables:", missing.join(", "));
  process.exit(2);
}

const base = process.env.STAGING_SUPABASE_URL.replace(/\/$/, "");
const edge = new URL(`${base}/functions/v1/dlice-orders`);
const expected = "https://higoadrzxnhzbbwhdbmh.supabase.co";
if (base !== expected || edge.origin !== expected || edge.pathname !== "/functions/v1/dlice-orders") {
  console.error("REFUSED: KDS/POS E2E is restricted to the known D'Lice staging project.");
  process.exit(2);
}

let branchId = "";
let productId = "";
let productSlug = "";
let productName = "";
let recipeId = "";
let selectedPricePolicy = null;
let ingredientIds = [];
let ingredientLabels = [];
const suffix = `${Date.now()}-${Math.random().toString(36).slice(2, 7)}`;
const operationId = `qa-pos-${suffix}`;
const deviceId = `qa-device-${suffix}`;
const note = `AUTOMATED QA E2E KDS/POS/stock; ${suffix}`;
const anon = process.env.STAGING_SUPABASE_PUBLIC_KEY;
const evidence = {
  status: "running",
  project: "dlice-staging",
  branch_id: branchId,
  product_id: null,
  recipe_id: null,
  operation_id: operationId,
  checks: [],
  cleanup_errors: [],
};
let ownerToken = "";
let cashierToken = "";
const cashierUserId = process.env.STAGING_CASHIER_USER_ID;
if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(cashierUserId || "")) {
  console.error("BLOCKED: STAGING_CASHIER_USER_ID must be a valid UUID; no QA mutations were made.");
  process.exit(2);
}
let ownerUserId = process.env.STAGING_OWNER_USER_ID;
let createdShiftId = null;
let cashReconciliationReason = "";
let cashReconciliationCreated = false;
let productionBatchId = null;
const stockSeedMovements = []; // retained for backwards-compatible artifact schema; no stock seeding is performed
let qaTenantId = "";

async function call(action, payload, token = cashierToken) {
  const response = await fetch(edge, {
    method: "POST",
    headers: { apikey: anon, authorization: `Bearer ${token}`, "content-type": "application/json" },
    body: JSON.stringify({ action, ...payload }),
  });
  const body = await response.json().catch(() => ({}));
  if (!response.ok && action === "admin-list-products" && response.status === 423) {
    throw new Error("STAGING_OWNER_PLATFORM_AUTH_NOT_CONFIGURED: admin-list-products is intentionally protected; verify the existing Owner profile is active, its Auth app_metadata.platform_owner is boolean true, and its exact UUID is in DLICE_PLATFORM_OWNER_USER_IDS. P01-P09 does not certify this Owner bypass.");
  }
  if (!response.ok) throw new Error(`${action} failed HTTP ${response.status}: ${String(body.error || "no error detail")}`);
  return body;
}

async function adminRows(table, filters) {
  const url = new URL(`${base}/rest/v1/${table}`);
  for (const [key, value] of Object.entries(filters)) url.searchParams.set(key, value);
  const response = await fetch(url, {
    headers: {
      ...serviceRoleHeaders(process.env.STAGING_SUPABASE_SERVICE_ROLE_KEY),
      accept: "application/json",
    },
  });
  if (!response.ok) throw new Error(`Read-only staging evidence query failed for ${table}: HTTP ${response.status}`);
  const rows = await response.json();
  assert.ok(Array.isArray(rows), `Staging evidence query for ${table} must return rows`);
  return rows;
}

async function expectStatus(action, payload, token, expectedStatus) {
  const response = await fetch(edge, {
    method: "POST",
    headers: { apikey: anon, authorization: `Bearer ${token}`, "content-type": "application/json" },
    body: JSON.stringify({ action, ...payload }),
  });
  const body = await response.json().catch(() => ({}));
  assert.equal(response.status, expectedStatus, `${action} must return HTTP ${expectedStatus}; response=${String(body.error || "")}`);
  return body;
}

function balanceOf(data, itemId) {
  return Number((data.balances || []).find((row) => row.inventory_item_id === itemId)?.on_hand ?? 0);
}

function pass(name, details = {}) {
  evidence.checks.push({ name, status: "PASS", ...details });
  console.log(`PASS ${name}`);
}


async function closeCreatedShift() {
  if (!createdShiftId || !cashierToken) return;
  try {
    const shifts = await call("erp-list-shifts", { branch_id: branchId });
    const shift = (shifts.shifts || []).find((row) => row.id === createdShiftId);
    if (shift?.status === "open") {
      const countedCashIdr = Number(shift.expected_cash_idr);
      assert.ok(Number.isSafeInteger(countedCashIdr) && countedCashIdr >= 0, "Cleanup expected cash must be a valid integer");
      if (!cashReconciliationCreated) {
        if (!cashReconciliationReason) cashReconciliationReason = `AUTOMATED QA cleanup reconciliation; ${suffix}`;
        const reconciled = await call("erp-reconcile-cash-drawer", {
          branch_id: branchId,
          shift_id: createdShiftId,
          counted_cash_idr: countedCashIdr,
          reason: cashReconciliationReason,
        });
        cashReconciliationCreated = true;
        evidence.cleanup_reconciliation_id = reconciled.reconciliation?.reconciliationId || null;
      }
      const closed = await call("erp-close-shift", {
        shift_id: createdShiftId,
        counted_cash_idr: countedCashIdr,
        notes: `AUTOMATED QA E2E close; ${suffix}`,
      });
      evidence.shift_close = closed;
    }
  } catch (error) {
    evidence.cleanup_errors.push(`shift close: ${error.message}`);
  }
}

async function main() {
  try {
    assert.notEqual(cashierUserId, ownerUserId, "STAGING_CASHIER_USER_ID must be a distinct identity from STAGING_OWNER_USER_ID.");
    assert.match(ownerUserId || "", /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i, "STAGING_OWNER_USER_ID must be an explicit valid UUID.");
    const ownerProfiles = await adminRows("admin_profiles", { select: "user_id,role,is_active", user_id: `eq.${ownerUserId}` });
    assert.equal(ownerProfiles.length, 1, "STAGING_OWNER_USER_ID must resolve to exactly one Owner profile.");
    assert.equal(ownerProfiles[0].role, "owner");
    assert.equal(ownerProfiles[0].is_active, true);
    const session = await tokenForExistingUser({
      baseUrl: base,
      publicKey: anon,
      serviceRoleKey: process.env.STAGING_SUPABASE_SERVICE_ROLE_KEY,
      userId: ownerUserId,
    });
    ownerToken = session.accessToken;
    ownerUserId = session.userId;
  } catch {
    throw new Error("STAGING_AUTH_BLOCKED: Existing confirmed staging Owner identity could not authenticate through a one-time magic link.");
  }

  // Owner has already provisioned the Cashier identity, active membership, and active Cashier job assignment.
  // Discover the assigned branch from the job assignment; no tenant/branch fixture alias is used.
  const membershipRows = await adminRows("tenant_memberships", {
    select: "tenant_id,user_id,role,permissions,status",
    user_id: `eq.${cashierUserId}`,
    status: "eq.active",
  });
  assert.equal(membershipRows.length, 1, "Existing Cashier must have exactly one active tenant membership");
  assert.equal(membershipRows[0].status, "active");
  assert.equal(membershipRows[0].role, "cashier", "Run the Owner Cashier/POS access action before POS E2E");
  assert.deepEqual(membershipRows[0].permissions, ["pos"], "Cashier membership must be least-privilege POS only");
  qaTenantId = membershipRows[0].tenant_id;

  const cashierPositions = await adminRows("job_positions", {
    select: "id,code,default_permissions,is_active",
    code: "eq.cashier",
  });
  assert.equal(cashierPositions.length, 1);
  assert.equal(cashierPositions[0].is_active, true);
  assert.deepEqual(cashierPositions[0].default_permissions, ["pos"]);
  const assignmentRows = await adminRows("branch_assignments", {
    select: "id,branch_id,user_id,job_position_id,employment_status,starts_on,ends_on,branches!inner(tenant_id,status)",
    user_id: `eq.${cashierUserId}`,
    employment_status: "eq.active",
  });
  const branchDate = new Date().toLocaleDateString("en-CA", { timeZone: "Asia/Jakarta" });
  const effectiveAssignments = assignmentRows.filter((row) =>
    row.starts_on <= branchDate && (!row.ends_on || row.ends_on >= branchDate) &&
    row.branches?.tenant_id === qaTenantId && row.branches?.status === "active" &&
    row.job_position_id === cashierPositions[0].id
  );
  assert.equal(effectiveAssignments.length, 1, "Cashier must have exactly one effective active branch assignment in the member tenant");
  branchId = effectiveAssignments[0].branch_id;
  evidence.branch_id = branchId;
  const branchRows = await adminRows("branches", {
    select: "id,tenant_id,status",
    id: `eq.${branchId}`,
    tenant_id: `eq.${qaTenantId}`,
  });
  assert.equal(branchRows.length, 1, "Assigned Cashier branch must exist in the same tenant as the membership");
  assert.equal(branchRows[0].status, "active");

  const profileRows = await adminRows("admin_profiles", {
    select: "user_id,role,permissions,is_active",
    user_id: `eq.${cashierUserId}`,
  });
  assert.equal(profileRows.length, 1);
  assert.equal(profileRows[0].is_active, true);
  assert.equal(profileRows[0].role, "branch_worker");
  assert.deepEqual(profileRows[0].permissions, ["pos"]);

  const cashierSession = await tokenForExistingUser({
    baseUrl: base,
    publicKey: anon,
    serviceRoleKey: process.env.STAGING_SUPABASE_SERVICE_ROLE_KEY,
    userId: cashierUserId,
  });
  assert.equal(cashierSession.userId, cashierUserId, "Auth session must belong to the designated existing Cashier");
  cashierToken = cashierSession.accessToken;
  evidence.cashier_user_id = cashierUserId;
  evidence.cashier_role = membershipRows[0].role;
  evidence.cashier_permissions = membershipRows[0].permissions;
  evidence.cashier_branch_assignment_id = effectiveAssignments[0].id;

  // Read-only business preflight. No product activation, price creation, recipe activation,
  // recipe-scope mapping, or Finished Goods policy changes are permitted in this E6 workflow.
  const catalog = await call("admin-list-products", {}, ownerToken);
  const products = catalog.products || [];
  const tenantCatalog = await adminRows("tenant_product_catalog", {
    select: "tenant_id,product_id,catalog_version,is_active,mapping_status,approved_by,approved_at,published_at",
    tenant_id: `eq.${qaTenantId}`,
  });
  const approvedMappings = tenantCatalog.filter((row) =>
    row.is_active && row.mapping_status === "approved" && row.approved_by && row.approved_at && row.published_at
  );
  const candidateProducts = approvedMappings.map((mapping) => ({
    mapping,
    product: products.find((row) => row.id === mapping.product_id),
  })).filter(({product}) => product && product.is_active &&
    !/qa|test|fixture|sample/i.test(`${product.slug || ""} ${product.name || ""}`));
  if (!candidateProducts.length) {
    throw new Error("STAGING_E6_BLOCKED: no Owner-approved, active, published non-QA tenant catalog product exists. No business mutations were made.");
  }

  const recipes = await call("erp-list-recipes", {}, ownerToken);
  const allRecipes = recipes.recipes || [];
  const pricePolicies = await adminRows("customer_price_policies", {
    select: "id,seller_tenant_id,customer_type,scope,branch_id,region_id,product_id,min_quantity,max_quantity,unit_price_idr,effective_from,effective_to,version",
    seller_tenant_id: `eq.${qaTenantId}`,
    customer_type: "eq.standard",
  });
  const recipeScopes = await adminRows("tenant_recipe_scopes", {
    select: "tenant_id,recipe_id,product_id,is_active,approved_by,approved_at",
    tenant_id: `eq.${qaTenantId}`,
  });
  const finishedGoodsPolicies = await adminRows("tenant_finished_goods_policies", {
    select: "tenant_id,product_id,tracking_enabled,reason,updated_by,updated_at",
    tenant_id: `eq.${qaTenantId}`,
  });
  const businessNow = new Date();
  const businessDate = new Date().toLocaleDateString("en-CA", { timeZone: "Asia/Jakarta" });
  const eligible = [];
  for (const candidate of candidateProducts) {
    const {product,mapping} = candidate;
    const policy = pricePolicies.filter((row) => row.product_id === product.id &&
      Number(row.min_quantity || 1) <= 1 && (row.max_quantity == null || Number(row.max_quantity) >= 1) &&
      new Date(row.effective_from) <= businessNow && (!row.effective_to || new Date(row.effective_to) > businessNow) &&
      (!row.branch_id || row.branch_id === branchId) &&
      (row.scope === "central" || (row.scope === "branch" && row.branch_id === branchId))
    ).sort((a,b) => Number(b.version)-Number(a.version) || Number(Boolean(b.branch_id))-Number(Boolean(a.branch_id)))[0];
    const recipe = allRecipes.filter((row) => row.product_id === product.id && row.status === "active" &&
      row.effective_from && row.effective_from <= businessDate && (!row.effective_to || row.effective_to >= businessDate) &&
      Number(row.yield_quantity) > 0 && row.yield_unit &&
      (row.recipe_ingredients || []).some((ingredient) => !ingredient.is_optional)
    ).sort((a,b) => Number(b.version)-Number(a.version))[0];
    const scope = recipeScopes.find((row) => row.product_id === product.id && row.recipe_id === recipe?.id &&
      row.is_active && row.approved_by && row.approved_at);
    const fgPolicy = finishedGoodsPolicies.find((row) => row.product_id === product.id && row.tracking_enabled);
    if (policy && recipe && scope && fgPolicy) eligible.push({product,mapping,policy,recipe,scope,fgPolicy});
  }
  if (!eligible.length) {
    throw new Error("STAGING_E6_BLOCKED: no single non-QA product has all prerequisites: approved/published tenant catalog, effective Standard price policy, active effective BOM/recipe, Owner-approved tenant recipe scope, and enabled Finished Goods policy. No business mutations were made.");
  }
  const chosen = eligible.sort((a,b) => Number(b.policy.version)-Number(a.policy.version))[0];
  ({id: productId, slug: productSlug, name: productName} = chosen.product);
  recipeId = chosen.recipe.id;
  selectedPricePolicy = chosen.policy;
  evidence.product_id = productId;
  evidence.recipe_id = recipeId;
  evidence.product = {name: productName, slug: productSlug, catalog_version: chosen.mapping.catalog_version};
  evidence.price_policy = {id: selectedPricePolicy.id, version: selectedPricePolicy.version,
    unit_price_idr: Number(selectedPricePolicy.unit_price_idr), customer_type: selectedPricePolicy.customer_type,
    scope: selectedPricePolicy.scope, effective_from: selectedPricePolicy.effective_from};
  evidence.owner_approvals = {catalog_approved_by: chosen.mapping.approved_by, catalog_approved_at: chosen.mapping.approved_at,
    recipe_scope_approved_by: chosen.scope.approved_by, recipe_scope_approved_at: chosen.scope.approved_at,
    finished_goods_tracking_enabled: chosen.fgPolicy.tracking_enabled};

  const recipe = chosen.recipe;
  assert.equal(recipe.product_id, productId);
  assert.ok(Number.isInteger(Number(recipe.version)) && Number(recipe.version) >= 1, "Recipe must have an explicit positive version");
  assert.ok(Number.isInteger(Number(recipe.version)) && Number(recipe.version) >= 1, "Recipe must have an explicit positive version");
  assert.ok(recipe.effective_from, "Recipe must have an effective-from date");
  const branchBusinessDate = new Date().toLocaleDateString("en-CA", { timeZone: "Asia/Jakarta" });
  assert.ok(recipe.effective_from <= branchBusinessDate, "Recipe version must be effective on the QA branch business date");
  assert.ok(!recipe.effective_to || recipe.effective_to >= branchBusinessDate, "Recipe version must not be expired on the QA branch business date");
  assert.ok(Number(recipe.yield_quantity) > 0 && recipe.yield_unit, "Recipe yield quantity and unit must be explicit");
  evidence.recipe_version = {
    recipe_id: recipe.id,
    version: Number(recipe.version),
    effective_from: recipe.effective_from,
    effective_to: recipe.effective_to,
    yield_quantity: Number(recipe.yield_quantity),
    yield_unit: recipe.yield_unit,
  };
  const recipeIngredients = (recipe.recipe_ingredients || []).filter((row) => !row.is_optional).map((row) => ({
    inventory_item_id: row.inventory_item_id,
    quantity_per_yield: Number(row.quantity_per_yield),
    unit: row.unit,
    is_optional: false,
  })).sort((a, b) => a.inventory_item_id.localeCompare(b.inventory_item_id));
  assert.ok(recipeIngredients.length > 0 && recipeIngredients.every((row) =>
    row.inventory_item_id && Number.isFinite(row.quantity_per_yield) && row.quantity_per_yield > 0 && row.unit
  ), "Approved BOM must contain valid required inventory ingredients");
  ingredientIds = recipeIngredients.map((row) => row.inventory_item_id);
  ingredientLabels = recipeIngredients.map((row) => row.inventory_item_id);
  pass("Owner-approved product has an active, effective-dated BOM and tenant recipe scope", evidence.recipe_version);

  // Require real Staging raw-material availability; do not seed or adjust inventory for acceptance.
  const inventory = await call("erp-list-inventory", { branch_id: branchId }, ownerToken);
  const rawBeforeProduction = {};
  for (const ingredient of recipeIngredients) {
    rawBeforeProduction[ingredient.inventory_item_id] = balanceOf(inventory, ingredient.inventory_item_id);
    assert.ok(rawBeforeProduction[ingredient.inventory_item_id] >= ingredient.quantity_per_yield,
      `Insufficient existing raw material stock for ${ingredient.inventory_item_id}; no stock was adjusted`);
  }

  const plannedOutput = Number(recipe.yield_quantity);
  const batchCreated = await call("erp-create-production-batch", {
    branch_id: branchId,
    recipe_id: recipeId,
    planned_quantity: plannedOutput,
    notes: `AUTOMATED QA production-floor batch; ${suffix}`,
  }, ownerToken);
  productionBatchId = batchCreated.batch?.id;
  assert.ok(productionBatchId, "Production batch must be created");
  await call("erp-start-production-batch", { batch_id: productionBatchId }, ownerToken);
  const productionConsumptionInput = recipeIngredients.map((row) => ({
    inventory_item_id: row.inventory_item_id,
    actual_quantity: row.quantity_per_yield,
  }));
  const completedBatch = await call("erp-complete-production-batch", {
    batch_id: productionBatchId,
    actual_good_quantity: plannedOutput,
    waste_quantity: 0,
    actual_consumptions: productionConsumptionInput,
  }, ownerToken);
  assert.equal(completedBatch.status, "completed");
  const productionOutputs = await adminRows("production_batch_outputs", {
    select: "id,tenant_id,branch_id,batch_id,product_id,available_quantity,reserved_quantity",
    batch_id: `eq.${productionBatchId}`,
  });
  assert.equal(productionOutputs.length, 1, "Completed batch must create one finished-goods output row");
  assert.equal(Number(productionOutputs[0].available_quantity), plannedOutput);
  const productionOutputMovements = await adminRows("finished_goods_movements", {
    select: "id,tenant_id,branch_id,product_id,output_id,batch_id,movement_type,quantity",
    batch_id: `eq.${productionBatchId}`,
    movement_type: "eq.production_output",
  });
  assert.equal(productionOutputMovements.length, 1, "Production completion must append one output ledger event");
  assert.equal(Number(productionOutputMovements[0].quantity), plannedOutput);

  const policyBeforeProduction = await adminRows("tenant_finished_goods_policies", {
    select: "tenant_id,product_id,tracking_enabled",
    tenant_id: `eq.${qaTenantId}`,
    product_id: `eq.${productId}`,
  });
  assert.ok(policyBeforeProduction.some((row) => row.tracking_enabled === true),
    "Finished Goods tracking must already be enabled by Owner before production or POS writes");
  const openingFinishedGoodsReconciliation = await call("erp-reconcile-finished-goods", {
    tenant_id: qaTenantId,
    branch_id: branchId,
    product_id: productId,
  }, ownerToken);
  assert.equal(openingFinishedGoodsReconciliation.reconciliation?.reconciled, true,
    "Opening production output must reconcile to the immutable Finished Goods ledger before tracking is enabled");
  assert.equal(Number(openingFinishedGoodsReconciliation.reconciliation?.mismatchCount), 0);
  evidence.opening_finished_goods_reconciliation = openingFinishedGoodsReconciliation.reconciliation;
  pass("Opening Finished Goods output reconciles before tenant tracking is enabled", evidence.opening_finished_goods_reconciliation);

  const afterProductionInventory = await call("erp-list-inventory", { branch_id: branchId }, ownerToken);
  const rawAfterProduction = {};
  for (const ingredient of recipeIngredients) {
    rawAfterProduction[ingredient.inventory_item_id] = balanceOf(afterProductionInventory, ingredient.inventory_item_id);
    assert.equal(Number((rawBeforeProduction[ingredient.inventory_item_id] - rawAfterProduction[ingredient.inventory_item_id]).toFixed(3)),
      ingredient.quantity_per_yield, `Production batch must issue BOM ingredient ${ingredient.inventory_item_id}`);
  }
  const finishedGoodsBeforeSale = await adminRows("production_batch_outputs", {
    select: "id,batch_id,available_quantity,reserved_quantity",
    tenant_id: `eq.${qaTenantId}`,
    branch_id: `eq.${branchId}`,
    product_id: `eq.${productId}`,
  });
  const finishedGoodsAvailableBeforeSale = finishedGoodsBeforeSale.reduce(
    (sum, row) => sum + Number(row.available_quantity), 0,
  );
  const rawBalancesBeforeSale = {...rawAfterProduction};
  evidence.production_batch = {
    batch_id: productionBatchId,
    planned_output: plannedOutput,
    finished_goods_output_id: productionOutputs[0].id,
    raw_materials_before: rawBeforeProduction,
    raw_materials_after_production: rawAfterProduction,
  };
  pass("Production batch issues raw materials and creates finished-goods stock", evidence.production_batch);

  const shifts = await call("erp-list-shifts", { branch_id: branchId }, cashierToken);
  const existingActorShift = (shifts.shifts || []).find((row) => row.status === "open" && row.opened_by === cashierUserId);
  assert.ok(!existingActorShift, "Refuse to reuse a pre-existing operational shift; reconcile/close it through normal operations first");
  const opened = await call("erp-open-shift", { branch_id: branchId, opening_cash_idr: 0 }, cashierToken);
  const shift = opened.shift;
  createdShiftId = shift.id;
  assert.ok(shift?.id && shift.status === "open", "A fresh isolated QA shift must be created for this run");

  const operation = {
    type: "pos-sale",
    branch_id: branchId,
    shift_id: shift.id,
    items: [{ slug: productSlug, quantity: 1 }],
    payment_method: "cash",
    customer_reference: `QA-${suffix}`,
    notes: note,
    discount_idr: 0,
  };
  const sale = await call("erp-create-pos-sale", {
    ...operation,
    idempotency_key: operationId,
  }, cashierToken);
  const saleId = sale.sale_id || sale.result?.sale_id;
  const saleTotalIdr = Number(sale.total_idr ?? sale.sale?.total_idr ?? sale.result?.total_idr);
  assert.ok(Number.isSafeInteger(saleTotalIdr) && saleTotalIdr > 0, "Sale must return a positive integer total resolved from the approved Standard price policy");
  assert.ok(saleId, "POS sale must return a sale ID");
  assert.equal(sale.payment_status || "paid", "paid");
  pass("POS sale commits with paid status", { sale_id: saleId, transaction_code: sale.transaction_code });

  // Read the persisted tender allocation independently of the Edge Function response.
  const tenderRows = await adminRows("pos_sale_tenders", {
    select: "id,sale_id,branch_id,tender_sequence,payment_method,amount_idr,created_by",
    sale_id: `eq.${saleId}`,
  });
  assert.equal(tenderRows.length, 1, "A cash POS sale must persist exactly one tender allocation");
  assert.equal(tenderRows[0].payment_method, "cash");
  assert.equal(Number(tenderRows[0].amount_idr), saleTotalIdr);
  evidence.tender_allocation = tenderRows[0];
  const saleItemRows = await adminRows("pos_sale_items", { select: "id,sale_id,product_id,quantity,unit_price_idr,line_total_idr,price_policy_id,price_policy_version,price_customer_type,price_scope,price_effective_from,price_resolved_at,price_snapshot", sale_id: `eq.${saleId}` });
  assert.equal(saleItemRows.length, 1, "One POS item must persist one immutable price snapshot");
  assert.equal(saleItemRows[0].product_id, productId);
  assert.equal(saleItemRows[0].price_policy_id, selectedPricePolicy.id);
  assert.equal(Number(saleItemRows[0].price_policy_version), Number(selectedPricePolicy.version));
  assert.equal(saleItemRows[0].price_customer_type, "standard");
  assert.equal(Number(saleItemRows[0].unit_price_idr), Number(selectedPricePolicy.unit_price_idr));
  assert.ok(saleItemRows[0].price_resolved_at && saleItemRows[0].price_snapshot, "Immutable price snapshot metadata must be persisted");
  evidence.price_snapshot = saleItemRows[0];
  pass("Persisted cash tender allocation and immutable Owner Standard price snapshot match the sale", evidence.tender_allocation);

  const directReplay = await call("erp-create-pos-sale", { ...operation, idempotency_key: operationId }, cashierToken);
  assert.equal(directReplay.sale_id, saleId, "Same idempotency key must return the original sale");
  assert.equal(directReplay.idempotent_replay, true);
  await expectStatus("erp-create-pos-sale", {
    ...operation,
    items: [{ slug: productSlug, quantity: 2 }],
    idempotency_key: operationId,
  }, cashierToken, 409);
  pass("POS idempotency replays exactly once and rejects changed payload");

  // Simulate a response lost after server commit: replay the exact operation through the offline sync API.
  const synced = await call("erp-sync-offline-operation", {
    device_id: deviceId,
    client_operation_id: operationId,
    operation,
  }, cashierToken);
  assert.equal(synced.result?.sale_id, saleId, "Offline replay must return the same committed sale");
  const syncedReplay = await call("erp-sync-offline-operation", {
    device_id: deviceId,
    client_operation_id: operationId,
    operation,
  }, cashierToken);
  assert.equal(syncedReplay.replayed, true, "Repeated offline replay must use the receipt");
  await expectStatus("erp-sync-offline-operation", {
    device_id: deviceId,
    client_operation_id: operationId,
    operation: { ...operation, notes: note + " changed" },
  }, cashierToken, 409);
  pass("Offline recovery shares the POS idempotency key and deduplicates receipt replay");

  const holdKey = `hold-${suffix}`;
  const holdPayload = { items: [{ slug: productSlug, quantity: 1 }], payment_method: "cash", notes: note, discount_idr: 0 };
  const held = await call("erp-hold-pos-order", {
    branch_id: branchId, shift_id: shift.id, hold_key: holdKey, payload: holdPayload,
  }, cashierToken);
  assert.equal(held.status, "held");
  const heldList = await call("erp-list-held-pos-orders", { branch_id: branchId }, cashierToken);
  assert.ok((heldList.held_orders || []).some((row) => row.id === held.hold_id), "Current cashier must see its active branch hold");
  const heldReplay = await call("erp-hold-pos-order", {
    branch_id: branchId, shift_id: shift.id, hold_key: holdKey, payload: holdPayload,
  }, cashierToken);
  assert.equal(heldReplay.hold_id, held.hold_id);
  assert.equal(heldReplay.idempotent_replay, true);
  await expectStatus("erp-hold-pos-order", {
    branch_id: branchId, shift_id: shift.id, hold_key: holdKey,
    payload: { ...holdPayload, items: [{ slug: productSlug, quantity: 2 }] },
  }, cashierToken, 409);
  const resumed = await call("erp-resume-pos-order", { branch_id: branchId, hold_id: held.hold_id }, cashierToken);
  assert.equal(resumed.status, "resumed");
  assert.deepEqual(resumed.payload, holdPayload);
  const resumedReplay = await call("erp-resume-pos-order", { branch_id: branchId, hold_id: held.hold_id }, cashierToken);
  assert.equal(resumedReplay.sale_idempotency_key, resumed.sale_idempotency_key);
  assert.equal(resumedReplay.idempotent_replay, true);
  pass("POS hold/resume is actor-scoped, payload-idempotent and returns a stable sale key", {
    hold_id: held.hold_id,
    sale_idempotency_key: resumed.sale_idempotency_key,
  });

  const ticketResponse = await call("erp-list-kitchen-tickets", { branch_id: branchId }, cashierToken);
  const ticket = (ticketResponse.tickets || []).find((row) => row.pos_sale_id === saleId);
  assert.ok(ticket, "A paid POS sale must create exactly one KDS ticket");
  assert.equal((ticket.kitchen_ticket_items || []).length, 1, "KDS ticket must contain the committed sale line");
  assert.equal(ticket.kitchen_ticket_items[0].product_name_snapshot, productName);
  const ticketCount = (ticketResponse.tickets || []).filter((row) => row.pos_sale_id === saleId).length;
  assert.equal(ticketCount, 1, "POS sale must create exactly one ticket");

  const fulfillmentRows = await adminRows("pos_sale_fulfillments", {
    select: "id,tenant_id,branch_id,sale_id,order_type,order_status,fulfillment_status,version",
    sale_id: `eq.${saleId}`,
  });
  assert.equal(fulfillmentRows.length, 1, "POS sale must create exactly one fulfillment aggregate");
  let fulfillment = fulfillmentRows[0];
  assert.equal(fulfillment.fulfillment_status, "queued");
  assert.equal(fulfillment.order_status, "received");
  const fulfillmentTransitions = [
    ["accepted", "confirmed"],
    ["preparing", "preparing"],
    ["ready", "ready_for_pickup"],
    ["fulfilled", "completed"],
  ];
  const fulfillmentEvidence = [];
  for (const [nextStatus, expectedOrderStatus] of fulfillmentTransitions) {
    const transition = await call("erp-transition-pos-fulfillment", {
      branch_id: branchId,
      sale_id: saleId,
      expected_version: Number(fulfillment.version),
      fulfillment_status: nextStatus,
      idempotency_key: `qa-fulfillment-${nextStatus}-${suffix}`,
      reason: `AUTOMATED QA POS fulfillment transition ${nextStatus}; ${suffix}`,
    }, cashierToken);
    assert.equal(transition.fulfillment_status, nextStatus);
    assert.equal(transition.order_status, expectedOrderStatus);
    assert.equal(Number(transition.version), Number(fulfillment.version) + 1);
    fulfillmentEvidence.push(transition);
    fulfillment = { ...fulfillment, fulfillment_status: nextStatus, order_status: expectedOrderStatus, version: transition.version };
  }
  const fulfillmentEvents = await adminRows("pos_sale_fulfillment_events", {
    select: "id,sale_id,fulfillment_id,domain,previous_status,next_status,version,event_type",
    sale_id: `eq.${saleId}`,
    order: "version.asc,domain.asc",
  });
  assert.equal(fulfillmentEvents.length, 8, "Each of four transitions must append independent order and fulfillment events");
  assert.equal(fulfillmentEvents.filter((row) => row.domain === "fulfillment").length, 4);
  assert.equal(fulfillmentEvents.filter((row) => row.domain === "order").length, 4);
  const fulfillmentAudit = await adminRows("admin_audit_logs", {
    select: "id,action,entity_type,entity_id,metadata",
    action: "eq.pos_sale_fulfillment_transitioned",
    entity_id: `eq.${fulfillment.id}`,
  });
  assert.equal(fulfillmentAudit.length, 4, "Every fulfillment transition must have a matching audit event");
  evidence.fulfillment = {
    fulfillment_id: fulfillment.id,
    order_status: fulfillment.order_status,
    fulfillment_status: fulfillment.fulfillment_status,
    version: fulfillment.version,
    transitions: fulfillmentEvidence,
    event_count: fulfillmentEvents.length,
    audit_event_count: fulfillmentAudit.length,
  };
  pass("POS fulfillment advances queued → accepted → preparing → ready → fulfilled with separate order status and audit trail", evidence.fulfillment);
  for (const status of ["accepted", "preparing", "ready", "served"]) {
    await call("erp-transition-kitchen-ticket", { ticket_id: ticket.id, status }, cashierToken);
  }
  const afterKitchen = await call("erp-list-kitchen-tickets", { branch_id: branchId }, cashierToken);
  const served = (afterKitchen.tickets || []).find((row) => row.id === ticket.id);
  assert.equal(served?.status, "served");
  assert.ok(Number(served.version) >= 5);
  pass("KDS ticket contains sale lines and transitions queued → accepted → preparing → ready → served", { ticket_id: ticket.id });

  const afterInventory = await call("erp-list-inventory", { branch_id: branchId }, ownerToken);
  const rawAfterSale = {};
  for (const ingredient of recipeIngredients) {
    rawAfterSale[ingredient.inventory_item_id] = balanceOf(afterInventory, ingredient.inventory_item_id);
    assert.equal(rawAfterSale[ingredient.inventory_item_id], rawBalancesBeforeSale[ingredient.inventory_item_id],
      `POS sale must not consume raw material ${ingredient.inventory_item_id}`);
  }
  const finishedGoodsAfterSale = await adminRows("production_batch_outputs", {
    select: "id,batch_id,available_quantity,reserved_quantity",
    tenant_id: `eq.${qaTenantId}`,
    branch_id: `eq.${branchId}`,
    product_id: `eq.${productId}`,
  });
  const finishedGoodsAvailableAfterSale = finishedGoodsAfterSale.reduce(
    (sum, row) => sum + Number(row.available_quantity), 0,
  );
  assert.equal(Number((finishedGoodsAvailableBeforeSale - finishedGoodsAvailableAfterSale).toFixed(3)), 1,
    "POS sale must deduct one unit from the tenant's finished-goods balance");
  const finishedGoodsSaleMovements = await adminRows("finished_goods_movements", {
    select: "id,tenant_id,branch_id,product_id,output_id,batch_id,sale_id,sale_item_id,movement_type,quantity",
    sale_id: `eq.${saleId}`,
  });
  assert.ok(finishedGoodsSaleMovements.length >= 1, "POS must append a finished-goods movement");
  assert.equal(Number(finishedGoodsSaleMovements.reduce((sum, row) => sum + Number(row.quantity), 0).toFixed(3)), 1);
  const finishedGoodsReconciliation = await call("erp-reconcile-finished-goods", {
    tenant_id: qaTenantId,
    branch_id: branchId,
    product_id: productId,
  }, ownerToken);
  assert.equal(finishedGoodsReconciliation.reconciliation?.reconciled, true);
  assert.equal(Number(finishedGoodsReconciliation.reconciliation?.mismatchCount), 0);
  evidence.finished_goods_sale_movements = finishedGoodsSaleMovements;
  evidence.finished_goods_reconciliation = finishedGoodsReconciliation.reconciliation;
  pass("POS deducts Finished Goods only; raw-material balance remains unchanged", {
    raw_materials_unchanged: true,
    finished_goods_before: finishedGoodsAvailableBeforeSale,
    finished_goods_after: finishedGoodsAvailableAfterSale,
    finished_goods_movement_count: finishedGoodsSaleMovements.length,
  });

  // Exercise the cash movement ledger through the authenticated Edge Function before reconciliation.
  const cashIn = await call("erp-record-cash-movement", {
    branch_id: branchId,
    shift_id: shift.id,
    movement_type: "cash_in",
    amount_idr: 50,
    reason: `AUTOMATED QA cash-in; ${suffix}`,
    idempotency_key: `qa-cashin-${suffix}`,
  });
  const cashOut = await call("erp-record-cash-movement", {
    branch_id: branchId,
    shift_id: shift.id,
    movement_type: "cash_out",
    amount_idr: 20,
    reason: `AUTOMATED QA cash-out; ${suffix}`,
    idempotency_key: `qa-cashout-${suffix}`,
  });
  assert.ok(cashIn.movement?.movementId && cashOut.movement?.movementId, "Both cash movements must return persisted IDs");
  const cashMovementRows = await adminRows("pos_shift_cash_movements", {
    select: "id,tenant_id,branch_id,shift_id,actor_user_id,movement_type,amount_idr,reason,idempotency_key",
    shift_id: `eq.${shift.id}`,
    order: "created_at.asc",
  });
  assert.equal(cashMovementRows.length, 2, "QA shift must contain exactly the two movements created by this run");
  assert.equal(cashMovementRows.reduce((sum, row) => sum + (row.movement_type === "cash_in" ? Number(row.amount_idr) : 0), 0), 50);
  assert.equal(cashMovementRows.reduce((sum, row) => sum + (row.movement_type === "cash_out" ? Number(row.amount_idr) : 0), 0), 20);
  evidence.cash_movements = cashMovementRows;
  pass("Cash-in and cash-out are persisted exactly once in the shift ledger", {
    cash_in_id: cashIn.movement.movementId,
    cash_out_id: cashOut.movement.movementId,
    cash_in_idr: 50,
    cash_out_idr: 20,
  });

  // Persist an authenticated cash-drawer reconciliation snapshot before closing this isolated QA shift.
  const liveShifts = await call("erp-list-shifts", { branch_id: branchId }, cashierToken);
  const liveShift = (liveShifts.shifts || []).find((row) => row.id === shift.id);
  assert.ok(liveShift && liveShift.status === "open", "QA shift must remain open before cash reconciliation");
  const countedCashIdr = Number(liveShift.expected_cash_idr);
  assert.ok(Number.isSafeInteger(countedCashIdr) && countedCashIdr >= 0, "Expected cash must be a valid integer amount");
  cashReconciliationReason = `AUTOMATED QA cash drawer reconciliation; ${suffix}`;
  const cashResponse = await call("erp-reconcile-cash-drawer", {
    branch_id: branchId,
    shift_id: shift.id,
    counted_cash_idr: countedCashIdr,
    reason: cashReconciliationReason,
  }, cashierToken);
  cashReconciliationCreated = true;
  const cashReconciliation = cashResponse.reconciliation;
  assert.ok(cashReconciliation?.reconciliationId, "Cash reconciliation must persist a snapshot ID");
  assert.equal(cashReconciliation.shiftId, shift.id);
  assert.equal(Number(cashReconciliation.countedCashIdr), countedCashIdr);
  assert.equal(Number(cashReconciliation.varianceIdr), 0, "QA counted cash must reconcile to zero variance");
  assert.equal(Number(cashReconciliation.expectedCashIdr), countedCashIdr);
  assert.equal(Number(cashReconciliation.ledger?.openingCashIdr), 0);
  assert.equal(Number(cashReconciliation.ledger?.cashSalesIdr), saleTotalIdr, "The POS cash sale must be included exactly once");
  assert.equal(Number(cashReconciliation.ledger?.cashInIdr), 50, "Cash-in movement must be included exactly once");
  assert.equal(Number(cashReconciliation.ledger?.cashOutIdr), 20, "Cash-out movement must be included exactly once");
  assert.equal(countedCashIdr, saleTotalIdr + 30, "Cash drawer total must equal sale total + cash-in 50 - cash-out 20");
  evidence.cash_reconciliation = {
    reconciliation_id: cashReconciliation.reconciliationId,
    shift_id: shift.id,
    expected_cash_idr: cashReconciliation.expectedCashIdr,
    counted_cash_idr: cashReconciliation.countedCashIdr,
    variance_idr: cashReconciliation.varianceIdr,
    ledger: cashReconciliation.ledger,
  };
  const snapshotRows = await adminRows("pos_cash_reconciliation_snapshots", {
    select: "id,tenant_id,branch_id,shift_id,actor_user_id,expected_cash_idr,counted_cash_idr,variance_idr,ledger_snapshot,reason,created_at",
    id: `eq.${cashReconciliation.reconciliationId}`,
  });
  assert.equal(snapshotRows.length, 1, "Exactly one immutable reconciliation snapshot must be persisted");
  assert.equal(snapshotRows[0].shift_id, shift.id);
  assert.equal(Number(snapshotRows[0].variance_idr), 0);
  evidence.cash_reconciliation_snapshot = snapshotRows[0];
  pass("Cash drawer snapshot persists before shift close", evidence.cash_reconciliation);

  // The close RPC independently recomputes the same ledger and writes its immutable close snapshot.
  await closeCreatedShift();
  const closedShifts = await call("erp-list-shifts", { branch_id: branchId }, cashierToken);
  const closedShift = (closedShifts.shifts || []).find((row) => row.id === shift.id);
  assert.equal(closedShift?.status, "closed", "The reconciled QA shift must close");
  assert.equal(Number(closedShift?.cash_variance_idr), 0, "Shift close must preserve zero variance");
  const closeSnapshots = await adminRows("pos_shift_close_snapshots", {
    select: "id,tenant_id,branch_id,shift_id,actor_user_id,expected_cash_idr,counted_cash_idr,variance_idr,ledger_snapshot,created_at",
    shift_id: `eq.${shift.id}`,
  });
  assert.equal(closeSnapshots.length, 1, "Exactly one immutable close snapshot must be persisted");
  assert.equal(Number(closeSnapshots[0].variance_idr), 0);
  assert.deepEqual(closeSnapshots[0].ledger_snapshot, snapshotRows[0].ledger_snapshot);
  evidence.shift_close_snapshot = closeSnapshots[0];
  pass("Shift close snapshot matches the reconciled ledger", {
    shift_id: shift.id,
    close_snapshot_id: closeSnapshots[0].id,
    variance_idr: closeSnapshots[0].variance_idr,
  });

  const sales = await call("erp-list-sales", { branch_id: branchId }, ownerToken);
  assert.equal((sales.sales || []).filter((row) => row.id === saleId).length, 1, "Sales report must show exactly one sale");
  const reconciliation = await call("erp-reconcile-pos-sale", { branch_id: branchId, sale_id: saleId }, ownerToken);
  assert.equal(reconciliation.sale?.payment_status, "paid");
  assert.equal(reconciliation.kitchen_ticket?.id, ticket.id);
  assert.equal(reconciliation.kitchen_ticket?.status, "served");
  assert.equal((reconciliation.items || []).length, 1);
  assert.equal((reconciliation.stock_movements || []).length, 0, "POS sale must not create raw-material stock movements");
  assert.ok((reconciliation.audit_events || []).some((event) => event.action === "pos_sale_created"));
  assert.ok((reconciliation.audit_events || []).some((event) => event.action === "kitchen_ticket_transition"));
  assert.equal(reconciliation.tender_source, "pos_sale_tenders");
  assert.equal((reconciliation.tenders || []).length, 1, "Cash POS reconciliation must expose the persisted tender row");
  assert.equal(Number(reconciliation.tender_total_idr), Number(reconciliation.sale.total_idr));
  assert.equal(reconciliation.tender_matches_sale_total, true, "Persisted tender allocation must equal the sale total");
  assert.ok(reconciliation.receipt?.id, "Immutable receipt snapshot must be returned");
  assert.equal(reconciliation.receipt.sale_id, saleId);
  assert.ok((reconciliation.finance_journal_entries || []).some((entry) => entry.source_id === saleId && entry.status === "posted"),
    "Finance journal must include the posted POS payment source");
  assert.equal(reconciliation.shift_snapshot?.id, shift.id, "POS reconciliation must return the exact cashier shift");
  assert.ok((reconciliation.cash_reconciliations || []).some((row) => row.shift_id === shift.id),
    "Cash reconciliation must include the transaction's shift");
  assert.equal(reconciliation.reconciliation_evidence?.tender_matches_sale_total, true);
  assert.equal(reconciliation.reconciliation_evidence?.immutable_receipt_present, true);
  assert.equal(reconciliation.reconciliation_evidence?.finance_journal_present, true);
  const receipt = await call("erp-get-pos-receipt", { branch_id: branchId, sale_id: saleId }, ownerToken);
  assert.equal(receipt.replayed, true, "Cash tender finalization should already have created the immutable receipt");
  assert.equal(receipt.receipt_id, reconciliation.receipt.id);
  assert.equal(receipt.snapshot.transaction_code, sale.transaction_code);
  const receiptReplay = await call("erp-get-pos-receipt", { branch_id: branchId, sale_id: saleId }, ownerToken);
  assert.equal(receiptReplay.receipt_id, receipt.receipt_id);
  assert.equal(receiptReplay.replayed, true);
  assert.deepEqual(receiptReplay.snapshot, receipt.snapshot, "Receipt replay must return the exact immutable snapshot");
  evidence.receipt_replay = { receipt_id: receipt.receipt_id, replayed: receiptReplay.replayed };
  evidence.pos_hold_resume = { hold_id: held.hold_id, sale_idempotency_key: resumed.sale_idempotency_key };
  pass("Immutable POS receipt retrieval is stable across repeated reads", { receipt_id: receipt.receipt_id });
  const cashAuditRows = await adminRows("admin_audit_logs", {
    select: "id,action,entity_type,entity_id,metadata,created_at",
    entity_id: `in.(${[
      cashIn.movement.movementId,
      cashOut.movement.movementId,
      cashReconciliation.reconciliationId,
      shift.id,
    ].join(",")})`,
  });
  const cashAuditActions = new Set(cashAuditRows.map((row) => row.action));
  for (const action of ["pos_cash_cash_in", "pos_cash_cash_out", "pos_cash_reconciled", "pos_shift_closed"]) {
    assert.ok(cashAuditActions.has(action), `Audit trail must include ${action}`);
  }
  evidence.cash_audit_events = cashAuditRows;
  pass("Cash movement, reconciliation and shift-close audit events are persisted", {
    audit_actions: [...cashAuditActions],
    audit_event_count: cashAuditRows.length,
  });
  pass("POS report, KDS, stock movements, balances and audit reconcile", {
    sale_id: saleId,
    ticket_id: ticket.id,
    stock_movement_count: reconciliation.stock_movements.length,
    finished_goods_movement_count: finishedGoodsSaleMovements.length,
    audit_actions: [...new Set((reconciliation.audit_events || []).map((event) => event.action))],
  });

  evidence.status = "PASS";
  evidence.sale_id = saleId;
  evidence.transaction_code = sale.transaction_code;
  evidence.ticket_id = ticket.id;
  evidence.cash_reconciliation_id = evidence.cash_reconciliation?.reconciliation_id || null;
  evidence.stock_before_sale = rawBalancesBeforeSale;
  evidence.stock_after_sale = rawAfterSale;
}

try {
  await main();
} catch (error) {
  const message = String(error?.message || "");
  const blocked = message.startsWith("STAGING_AUTH_BLOCKED:") || message.startsWith("STAGING_E6_BLOCKED:");
  evidence.status = blocked ? "BLOCKED" : "FAIL";
  evidence.error = blocked ? message : String(error?.stack || error);
  console.error(blocked ? message : error);
  process.exitCode = 1;
} finally {
  if (evidence.status !== "PASS" && stockSeedMovements.length && !productionBatchId && ownerToken) {
    for (const movement of [...stockSeedMovements].reverse()) {
      try {
        const reversed = await call("erp-stock-movement", {
          branch_id: branchId,
          inventory_item_id: movement.inventory_item_id,
          movement_type: "adjustment_out",
          quantity: movement.quantity,
          notes: `AUTOMATED QA compensation for pre-production failure; ${suffix}; source movement ${movement.movement_id || "unresolved"}`,
        }, ownerToken);
        if (!reversed.movement_id) throw new Error("Compensating stock movement ID was not returned");
        evidence.cleanup_stock_compensations ??= [];
        evidence.cleanup_stock_compensations.push({
          source_movement_id: movement.movement_id || null,
          compensation_movement_id: reversed.movement_id,
          inventory_item_id: movement.inventory_item_id,
          quantity: movement.quantity,
        });
      } catch (error) {
        evidence.cleanup_errors.push(`stock seed compensation ${movement.inventory_item_id}: ${error.message}`);
      }
    }
  }
  await closeCreatedShift();
  // No product, catalog, recipe, price, or Finished Goods approval state is modified by this workflow.
  if (cashierToken) {
    try {
      const revoked = await revokeLocalSession({
        baseUrl: base,
        publicKey: anon,
        accessToken: cashierToken,
      });
      if (!revoked) evidence.cleanup_errors.push("Cashier temporary session revocation was not confirmed");
    } catch {
      evidence.cleanup_errors.push("Cashier temporary session revocation failed");
    }
  }
  if (ownerToken) {
    try {
      const revoked = await revokeLocalSession({
        baseUrl: base,
        publicKey: anon,
        accessToken: ownerToken,
      });
      if (!revoked) evidence.cleanup_errors.push("Owner temporary session revocation was not confirmed");
    } catch {
      evidence.cleanup_errors.push("Owner temporary session revocation failed");
    }
  }
  if (evidence.cleanup_errors.length) {
    evidence.status = "FAIL";
    evidence.error = [evidence.error, "QA fixture cleanup failed; inspect cleanup_errors before rerun."]
      .filter(Boolean).join(" ");
    process.exitCode = 1;
  }
  await mkdir("artifacts", { recursive: true });
  await writeFile("artifacts/kds-pos-stock-reconciliation.json", JSON.stringify(evidence, null, 2) + "\n");
  console.log(`E2E evidence status: ${evidence.status}`);
}
