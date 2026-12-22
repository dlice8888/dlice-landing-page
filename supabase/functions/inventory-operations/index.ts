import { createClient } from "https://esm.sh/@supabase/supabase-js@2.57.4";

const SUPABASE_URL = Deno.env.get("SUPABASE_URL") ?? "";
const secretKeysRaw = Deno.env.get("SUPABASE_SECRET_KEYS");
const SERVICE_KEY = secretKeysRaw ? JSON.parse(secretKeysRaw)["default"] : Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
const publishableKeysRaw = Deno.env.get("SUPABASE_PUBLISHABLE_KEYS");
const PUBLIC_KEY = publishableKeysRaw ? JSON.parse(publishableKeysRaw)["default"] : Deno.env.get("SUPABASE_ANON_KEY");
const admin = createClient(SUPABASE_URL, SERVICE_KEY, { auth: { persistSession: false } });
const authClient = createClient(SUPABASE_URL, PUBLIC_KEY, { auth: { persistSession: false } });
const ownerIds = new Set((Deno.env.get("DLICE_PLATFORM_OWNER_USER_IDS") ?? "")
  .split(",").map((v) => v.trim()).filter((v) => /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(v)));
const allowedOrigins = new Set((Deno.env.get("DLICE_ALLOWED_ORIGINS") ?? "")
  .split(",").map((v) => v.trim()).filter((v) => /^https:\/\/[a-z0-9.-]+(?::\d+)?$/.test(v)));
const cors = (origin: string | null) => ({
  ...(origin && allowedOrigins.has(origin) ? { "Access-Control-Allow-Origin": origin } : {}),
  "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-requested-with",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Vary": "Origin",
});
const reply = (body: unknown, status = 200, origin: string | null = null) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors(origin), "Content-Type": "application/json", "Cache-Control": "no-store" } });
const fail = (message: string, status = 400, origin: string | null = null) => reply({ error: message }, status, origin);
const text = (v: unknown, max = 160) => typeof v === "string" ? v.trim().slice(0, max) : "";
const uuid = (v: unknown) => typeof v === "string" && /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(v);
const buckets = new Set(["available", "reserved", "quarantine", "damaged", "in_transit"]);
const isObject = (v: unknown): v is Record<string, unknown> => !!v && typeof v === "object" && !Array.isArray(v);

async function actorFor(req: Request) {
  const token = req.headers.get("Authorization")?.replace(/^Bearer\s+/i, "");
  if (!token) return null;
  const { data, error } = await authClient.auth.getUser(token);
  if (error || !data.user) return null;
  const { data: profile, error: profileError } = await admin.from("admin_profiles")
    .select("role,is_active").eq("user_id", data.user.id).maybeSingle();
  if (profileError || !profile?.is_active) return null;
  const isPlatformOwner = profile.role === "owner" &&
    data.user.app_metadata?.platform_owner === true && ownerIds.has(data.user.id);
  return { user: data.user, isPlatformOwner };
}

async function authorizeBranch(actor: Awaited<ReturnType<typeof actorFor>>, tenantId: string, branchId: string) {
  if (!actor) return false;
  const { data: membership, error } = await admin.from("tenant_memberships")
    .select("permissions,role").eq("tenant_id", tenantId).eq("user_id", actor.user.id)
    .eq("status", "active").maybeSingle();
  if (error || !membership) return false;
  const permissions = Array.isArray(membership.permissions) ? membership.permissions : [];
  if (!actor.isPlatformOwner && !permissions.includes("*") && !permissions.includes("inventory")) return false;
  const { data: branchAccess, error: branchError } = await admin.rpc("pos_actor_can_access_branch", {
    p_actor_user_id: actor.user.id, p_tenant_id: tenantId, p_branch_id: branchId,
  });
  return !branchError && branchAccess === true;
}

Deno.serve(async (req: Request) => {
  const origin = req.headers.get("Origin");
  if (req.method === "OPTIONS") {
    if (origin && !allowedOrigins.has(origin)) return fail("Origin tidak diizinkan.", 403, origin);
    return new Response("ok", { headers: cors(origin) });
  }
  if (req.method !== "POST") return fail("Metode tidak didukung.", 405, origin);
  if (origin && !allowedOrigins.has(origin)) return fail("Origin tidak diizinkan.", 403, origin);
  if (!SUPABASE_URL || !SERVICE_KEY || !PUBLIC_KEY) return fail("Konfigurasi server belum lengkap.", 500, origin);

  let body: Record<string, unknown>;
  try {
    if (Number(req.headers.get("content-length") ?? "0") > 100_000) return fail("Permintaan terlalu besar.", 413, origin);
    const parsed: unknown = await req.json();
    if (!isObject(parsed)) return fail("Format permintaan tidak valid.", 400, origin);
    body = parsed;
  } catch { return fail("Format permintaan tidak valid.", 400, origin); }

  const actor = await actorFor(req);
  if (!actor) return fail("Sesi operasional tidak valid.", 401, origin);
  const action = text(body.action, 64);
  const tenantId = text(body.tenant_id, 36);
  const branchId = text(body.branch_id, 36);
  if (!uuid(tenantId) || !uuid(branchId)) return fail("Tenant atau cabang tidak valid.", 422, origin);
  if (!await authorizeBranch(actor, tenantId, branchId)) return fail("Akses inventory untuk tenant/cabang ini ditolak.", 403, origin);

  if (action === "request-uom-conversion") {
    const itemId = text(body.inventory_item_id, 36);
    const fromUnit = text(body.from_unit, 24), toUnit = text(body.to_unit, 24);
    const factor = typeof body.factor === "number" ? body.factor :
      typeof body.factor === "string" && body.factor.trim() !== "" ? Number(body.factor) : NaN;
    const effectiveFrom = text(body.effective_from, 10), effectiveTo = body.effective_to == null ? null : text(body.effective_to, 10);
    if (!uuid(itemId) || !fromUnit || !toUnit || !Number.isFinite(factor) || factor <= 0 ||
      !/^\d{4}-\d{2}-\d{2}$/.test(effectiveFrom) ||
      (effectiveTo !== null && !/^\d{4}-\d{2}-\d{2}$/.test(effectiveTo))) {
      return fail("Data konversi UOM tidak valid.", 422, origin);
    }
    const { data, error } = await admin.rpc("inventory_uom_request_conversion", {
      p_tenant_id: tenantId, p_branch_id: branchId, p_inventory_item_id: itemId,
      p_from_unit: fromUnit, p_to_unit: toUnit, p_factor: factor,
      p_effective_from: effectiveFrom, p_effective_to: effectiveTo,
      p_actor_user_id: actor.user.id, p_idempotency_key: text(body.idempotency_key, 160),
    });
    if (error) return fail(error.message, 422, origin);
    return reply({ uom_conversion_request: data }, 201, origin);
  }

  if (action === "review-uom-conversion") {
    const requestId = text(body.request_id, 36);
    const decision = text(body.decision, 16);
    if (!uuid(requestId) || !["approve", "reject"].includes(decision)) {
      return fail("Permintaan review UOM tidak valid.", 422, origin);
    }
    const { data: request, error: requestError } = await admin.from("inventory_uom_conversion_requests")
      .select("id,tenant_id,branch_id,status").eq("id", requestId).maybeSingle();
    if (requestError || !request || request.tenant_id !== tenantId || request.branch_id !== branchId) {
      return fail("Permintaan konversi tidak ditemukan pada scope ini.", 404, origin);
    }
    const { data, error } = await admin.rpc("inventory_uom_review_conversion", {
      p_request_id: requestId, p_approver_user_id: actor.user.id,
      p_decision: decision, p_review_note: text(body.review_note, 1000) || null,
    });
    if (error) return fail(error.message, 422, origin);
    return reply({ uom_conversion_review: data }, 200, origin);
  }

  if (action === "create-stock-count") {
    const items = body.items;
    if (!Array.isArray(items) || items.length < 1 || items.length > 1000 ||
      items.some((item) => !isObject(item) || !uuid(item.inventory_item_id)) ||
      new Set(items.map((item) => (item as Record<string, unknown>).inventory_item_id)).size !== items.length) {
      return fail("Daftar item stock opname tidak valid atau mengandung duplikasi.", 422, origin);
    }
    const warehouseId = text(body.warehouse_id, 36), binId = text(body.bin_id, 36);
    const bucket = text(body.stock_bucket, 24);
    if (!uuid(warehouseId) || !uuid(binId) || !buckets.has(bucket)) return fail("Warehouse, bin, atau bucket tidak valid.", 422, origin);
    const { data, error } = await admin.rpc("inventory_create_stock_count_v2", {
      p_count_number: text(body.count_number, 80), p_tenant_id: tenantId, p_branch_id: branchId,
      p_warehouse_id: warehouseId, p_bin_id: binId, p_stock_bucket: bucket, p_items: items,
      p_actor_user_id: actor.user.id, p_idempotency_key: text(body.idempotency_key, 160),
      p_notes: text(body.notes, 1000) || null,
    });
    if (error) return fail(error.message, 422, origin);
    return reply({ stock_count: data }, 200, origin);
  }

  if (action === "record-stock-count" || action === "approve-stock-count") {
    const countId = text(body.count_id, 36);
    if (!uuid(countId)) return fail("ID stock opname tidak valid.", 422, origin);
    const { data: count, error: countError } = await admin.from("stock_counts")
      .select("id,tenant_id,branch_id,warehouse_id,bin_id,status").eq("id", countId).maybeSingle();
    if (countError || !count || count.tenant_id !== tenantId || count.branch_id !== branchId) {
      return fail("Stock opname tidak ditemukan pada scope ini.", 404, origin);
    }
    if (action === "record-stock-count") {
      const itemId = text(body.item_id, 36);
      const quantity = typeof body.counted_quantity === "number" ? body.counted_quantity :
        typeof body.counted_quantity === "string" && body.counted_quantity.trim() !== "" ? Number(body.counted_quantity) : NaN;
      const unit = text(body.counted_unit, 24);
      if (!uuid(itemId) || !Number.isFinite(quantity) || quantity < 0 || quantity > 100000000 || !unit) {
        return fail("Kuantitas atau satuan hitung tidak valid.", 422, origin);
      }
      const { data, error } = await admin.rpc("inventory_update_stock_count_item_v2", {
        p_count_id: countId, p_item_id: itemId, p_counted_quantity: quantity,
        p_counted_unit: unit, p_actor_user_id: actor.user.id,
      });
      if (error) return fail(error.message, 422, origin);
      return reply({ count_item: data }, 200, origin);
    }
    const { data, error } = await admin.rpc("inventory_post_stock_count_v2", {
      p_count_id: countId, p_approver_user_id: actor.user.id,
    });
    if (error) return fail(error.message, 422, origin);
    return reply({ stock_count: data }, 200, origin);
  }

  if (action === "create-warehouse-bin") {
    const warehouseId = text(body.warehouse_id, 36);
    const code = text(body.code, 40).toUpperCase();
    const name = text(body.name, 120);
    const binType = text(body.bin_type, 24) || "storage";
    if (!uuid(warehouseId) || !/^[A-Z0-9_-]{1,40}$/.test(code) || !name ||
      !["storage", "receiving", "picking", "quarantine", "production", "dispatch"].includes(binType)) {
      return fail("Data warehouse bin tidak valid.", 422, origin);
    }
    const { data: warehouse, error: warehouseError } = await admin.from("warehouses")
      .select("id").eq("id", warehouseId).eq("tenant_id", tenantId).eq("branch_id", branchId).eq("is_active", true).maybeSingle();
    if (warehouseError || !warehouse) return fail("Warehouse tidak ditemukan pada scope ini.", 404, origin);
    const { data, error } = await admin.from("warehouse_bins").insert({
      tenant_id: tenantId, branch_id: branchId, warehouse_id: warehouseId, code, name, bin_type: binType,
    }).select("id,code,name,bin_type,is_active").single();
    if (error) return fail(error.message, 422, origin);
    return reply({ bin: data }, 201, origin);
  }

  if (action === "save-replenishment-policy") {
    const warehouseId = text(body.warehouse_id, 36);
    const itemId = text(body.inventory_item_id, 36);
    const min = Number(body.min_quantity_base), max = Number(body.max_quantity_base);
    const reorder = Number(body.reorder_quantity_base), lead = Number(body.lead_time_days ?? 0);
    if (!uuid(warehouseId) || !uuid(itemId) || !Number.isFinite(min) || !Number.isFinite(max) ||
      !Number.isFinite(reorder) || !Number.isInteger(lead) || min < 0 || max <= min || reorder <= 0 || lead < 0 || lead > 365) {
      return fail("Policy replenishment tidak valid.", 422, origin);
    }
    const { data: warehouse, error: warehouseError } = await admin.from("warehouses")
      .select("id").eq("id", warehouseId).eq("tenant_id", tenantId).eq("branch_id", branchId).eq("is_active", true).maybeSingle();
    if (warehouseError || !warehouse) return fail("Warehouse tidak ditemukan pada scope ini.", 404, origin);
    const { data: mapping, error: mappingError } = await admin.from("tenant_inventory_catalog")
      .select("inventory_item_id").eq("tenant_id", tenantId).eq("inventory_item_id", itemId).eq("is_active", true).maybeSingle();
    if (mappingError || !mapping) return fail("Item inventory belum aktif pada tenant ini.", 422, origin);
    const { data, error } = await admin.from("inventory_replenishment_policies").upsert({
      tenant_id: tenantId, branch_id: branchId, warehouse_id: warehouseId, inventory_item_id: itemId,
      min_quantity_base: min, max_quantity_base: max, reorder_quantity_base: reorder,
      lead_time_days: lead, created_by: actor.user.id, updated_at: new Date().toISOString(),
    }, { onConflict: "tenant_id,warehouse_id,inventory_item_id" })
      .select("id,warehouse_id,inventory_item_id,min_quantity_base,max_quantity_base,reorder_quantity_base,lead_time_days,is_active").single();
    if (error) return fail(error.message, 422, origin);
    return reply({ replenishment_policy: data }, 200, origin);
  }

  if (action === "list-stock-balances" || action === "list-replenishment-suggestions" || action === "list-warehouse-bins") {
    const table = action === "list-stock-balances" ? "inventory_stock_balances" :
      action === "list-replenishment-suggestions" ? "inventory_replenishment_suggestions" : "warehouse_bins";
    const { data, error } = await admin.from(table).select("*").eq("tenant_id", tenantId).eq("branch_id", branchId).limit(1000);
    if (error) return fail("Data inventory belum tersedia atau belum dimigrasikan.", 503, origin);
    return reply({ [action.replace("list-", "")]: data ?? [] }, 200, origin);
  }

  if (action === "create-replenishment-request") {
    const policyId = text(body.policy_id, 36);
    if (!uuid(policyId)) return fail("Policy replenishment tidak valid.", 422, origin);
    const { data, error } = await admin.rpc("inventory_create_replenishment_request", {
      p_tenant_id: tenantId, p_branch_id: branchId, p_policy_id: policyId,
      p_actor_user_id: actor.user.id, p_idempotency_key: text(body.idempotency_key, 160),
      p_notes: text(body.notes, 500) || null,
    });
    if (error) return fail(error.message, 422, origin);
    return reply({ replenishment_request: data }, 201, origin);
  }

  if (action === "list-replenishment-requests") {
    const { data, error } = await admin.from("inventory_replenishment_requests")
      .select("id,policy_id,warehouse_id,inventory_item_id,requested_quantity_base,available_quantity_base,base_unit,lead_time_days,status,requested_by,requested_at,notes")
      .eq("tenant_id", tenantId).eq("branch_id", branchId)
      .order("requested_at", { ascending: false }).limit(500);
    if (error) return fail("Data permintaan replenishment belum tersedia atau belum dimigrasikan.", 503, origin);
    return reply({ replenishment_requests: data ?? [] }, 200, origin);
  }

  if (action === "request-fg-inventory-mapping") {
    const productId = text(body.product_id, 36), itemId = text(body.inventory_item_id, 36);
    const warehouseId = text(body.warehouse_id, 36), binId = text(body.bin_id, 36);
    const baseUnit = text(body.base_unit, 24);
    if (!uuid(productId) || !uuid(itemId) || !uuid(warehouseId) || !uuid(binId) || !baseUnit) {
      return fail("Mapping produk Finished Goods ke inventory tidak valid.", 422, origin);
    }
    const { data, error } = await admin.rpc("finished_goods_inventory_mapping_request", {
      p_tenant_id: tenantId, p_branch_id: branchId, p_product_id: productId,
      p_inventory_item_id: itemId, p_warehouse_id: warehouseId, p_bin_id: binId,
      p_base_unit: baseUnit, p_actor_user_id: actor.user.id,
      p_idempotency_key: text(body.idempotency_key, 160),
    });
    if (error) return fail(error.message, 422, origin);
    return reply({ finished_goods_mapping_request: data }, 201, origin);
  }

  if (action === "review-fg-inventory-mapping") {
    const requestId = text(body.request_id, 36), decision = text(body.decision, 16);
    if (!uuid(requestId) || !["approve", "reject"].includes(decision)) {
      return fail("Review mapping Finished Goods tidak valid.", 422, origin);
    }
    const { data: request, error: requestError } = await admin.from("finished_goods_inventory_mapping_requests")
      .select("id,tenant_id,branch_id,status").eq("id", requestId).maybeSingle();
    if (requestError || !request || request.tenant_id !== tenantId || request.branch_id !== branchId) {
      return fail("Request mapping tidak ditemukan pada scope cabang ini.", 404, origin);
    }
    const { data, error } = await admin.rpc("finished_goods_inventory_mapping_review", {
      p_request_id: requestId, p_approve: decision === "approve", p_actor_user_id: actor.user.id,
    });
    if (error) return fail(error.message, 422, origin);
    return reply({ finished_goods_mapping_review: data }, 200, origin);
  }

  if (action === "sync-fg-inventory-movement") {
    const movementId = text(body.movement_id, 36);
    if (!uuid(movementId)) return fail("Movement Finished Goods tidak valid.", 422, origin);
    const { data: outbox, error: outboxError } = await admin.from("finished_goods_inventory_outbox")
      .select("id,tenant_id,branch_id,status").eq("movement_id", movementId).maybeSingle();
    if (outboxError || !outbox || outbox.tenant_id !== tenantId || outbox.branch_id !== branchId) {
      return fail("Event Finished Goods tidak ditemukan pada scope ini.", 404, origin);
    }
    const { data, error } = await admin.rpc("finished_goods_inventory_post_movement", {
      p_movement_id: movementId, p_actor_user_id: actor.user.id,
    });
    if (error) return fail(error.message, 422, origin);
    return reply({ finished_goods_inventory_sync: data }, 200, origin);
  }

  if (action === "list-fg-inventory-outbox") {
    const { data, error } = await admin.from("finished_goods_inventory_outbox")
      .select("id,movement_id,status,mapping_id,inventory_ledger_id,error_code,attempts,created_at,processed_at")
      .eq("tenant_id", tenantId).eq("branch_id", branchId)
      .order("created_at", { ascending: false }).limit(500);
    if (error) return fail("Outbox Finished Goods belum tersedia atau belum dimigrasikan.", 503, origin);
    return reply({ finished_goods_inventory_outbox: data ?? [] }, 200, origin);
  }

  if (action === "create-bin-transfer") {
    const destinationBranchId = text(body.destination_branch_id, 36);
    const sourceWarehouseId = text(body.source_warehouse_id, 36);
    const sourceBinId = text(body.source_bin_id, 36);
    const destinationWarehouseId = text(body.destination_warehouse_id, 36);
    const destinationBinId = text(body.destination_bin_id, 36);
    const items = body.items;
    if (!uuid(destinationBranchId) || !uuid(sourceWarehouseId) || !uuid(sourceBinId) ||
      !uuid(destinationWarehouseId) || !uuid(destinationBinId) ||
      !Array.isArray(items) || items.length < 1 || items.length > 500 ||
      items.some((item) => !isObject(item) || !uuid(item.inventory_item_id) ||
        !Number.isFinite(Number(item.quantity)) || Number(item.quantity) <= 0 ||
        !text(item.unit, 24)) ||
      new Set(items.map((item) => (item as Record<string, unknown>).inventory_item_id)).size !== items.length) {
      return fail("Data transfer inventory tidak valid atau mengandung item duplikat.", 422, origin);
    }
    if (!await authorizeBranch(actor, tenantId, destinationBranchId)) {
      return fail("Akses cabang tujuan transfer ditolak.", 403, origin);
    }
    const { data, error } = await admin.rpc("inventory_create_bin_transfer", {
      p_tenant_id: tenantId, p_source_branch_id: branchId, p_source_warehouse_id: sourceWarehouseId,
      p_source_bin_id: sourceBinId, p_destination_branch_id: destinationBranchId,
      p_destination_warehouse_id: destinationWarehouseId, p_destination_bin_id: destinationBinId,
      p_transfer_number: text(body.transfer_number, 80), p_items: items,
      p_actor_user_id: actor.user.id, p_idempotency_key: text(body.idempotency_key, 160),
      p_notes: text(body.notes, 1000) || null,
    });
    if (error) return fail(error.message, 422, origin);
    return reply({ inventory_transfer: data }, 201, origin);
  }

  if (action === "transition-bin-transfer") {
    const transferId = text(body.transfer_id, 36);
    const transition = text(body.transition, 16);
    if (!uuid(transferId) || !["approve", "pick", "ship", "receive", "reconcile"].includes(transition)) {
      return fail("Transisi transfer inventory tidak valid.", 422, origin);
    }
    const { data: transfer, error: transferError } = await admin.from("inventory_bin_transfers")
      .select("id,tenant_id,source_branch_id,destination_branch_id")
      .eq("id", transferId).eq("tenant_id", tenantId).maybeSingle();
    if (transferError || !transfer || transfer.source_branch_id !== branchId) {
      return fail("Transfer tidak ditemukan pada scope cabang asal.", 404, origin);
    }
    if (!await authorizeBranch(actor, tenantId, transfer.destination_branch_id)) {
      return fail("Akses cabang tujuan transfer ditolak.", 403, origin);
    }
    const { data, error } = await admin.rpc("inventory_transition_bin_transfer", {
      p_transfer_id: transferId, p_action: transition, p_actor_user_id: actor.user.id,
      p_note: text(body.note, 1000) || null,
    });
    if (error) return fail(error.message, 422, origin);
    return reply({ inventory_transfer: data }, 200, origin);
  }

  return fail("Aksi inventory tidak dikenal.", 404, origin);
});
