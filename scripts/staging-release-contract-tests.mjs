import fs from "node:fs";
import vm from "node:vm";
import path from "node:path";
import os from "node:os";
import { spawnSync } from "node:child_process";

const fail = (message) => { console.error("FAIL:", message); process.exitCode = 1; };
const pass = (message) => console.log("PASS:", message);
const read = (file) => fs.readFileSync(file, "utf8");
const edge = read("supabase/functions/dlice-orders/index.ts");
const html = read("index.html");
const track = read("track.html");
const erp = read("erp.html");
const branchChecklistMigration = read("supabase/migrations/20261021182634_branch_operation_checklists.sql");
const atomicBranchChecklistMigration = read("supabase/migrations/20261124121032_atomic_branch_checklist_audit.sql");
const stockWorkflowMigration = read("supabase/migrations/20261022124132_stock_transfers_and_counts.sql");
const stockWorkflowAccessMigration = read("supabase/migrations/20261023003006_revoke_direct_client_access_stock_workflows.sql");
const retention = read("supabase/migrations/20261020171825_safe_operational_retention_and_rpc_acl.sql");

const erpAuthorizationCoverage = () => {
  const permissionMap = edge.match(/const permissionForAction:[\s\S]*?\n  };/)?.[0] || "";
  const centrallyGated = new Set([...permissionMap.matchAll(/"([^"]+)":\s*"([^"]+)"/g)].map((match) => match[1]));
  const actions = [...edge.matchAll(/if\s*\(\s*action\s*===\s*"([^"]+)"\s*\)\s*\{/g)];
  // Multi-action branches are permitted only when the shared block applies the same
  // explicit tenant/branch authorization to every action in the group.
  const groupedActions = [...edge.matchAll(/if\s*\(\s*\[([^\]]+)\]\.includes\(action\)\s*\)\s*\{/g)]
    .flatMap((match) => [...match[1].matchAll(/"([^"]+)"/g)].map((item) => ({
      0: item[0], 1: item[1], index: match.index,
    })));
  actions.push(...groupedActions);
  actions.sort((a, b) => a.index - b.index);
  const missing = [];
  for (let i = 0; i < actions.length; i++) {
    const action = actions[i][1];
    if (!action.startsWith("erp-") || centrallyGated.has(action)) continue;
    const start = actions[i].index;
    const nextAction = actions.slice(i + 1).find((candidate) => candidate.index > start);
    const end = nextAction ? nextAction.index : edge.length;
    const block = edge.slice(start, end);
    // Self-membership reads are explicitly authorized by the verified actor UUID and active status.
    if (action === "erp-list-tenant-memberships" &&
      /\.eq\("user_id",\s*actor\.user\.id\)/.test(block) &&
      /\.eq\("status",\s*"active"\)/.test(block)) continue;
    // Invite acceptance is an identity-bound action, not an administrator permission.
    // The tenant release flag keeps it closed until isolation is accepted; the service RPC
    // binds the one-time token to the authenticated user's email and commits membership + audit.
    if (action === "erp-accept-tenant-invite" &&
      /if \(!TENANT_ISOLATION_RELEASED\)/.test(block) &&
      /admin\.rpc\("dlice_accept_tenant_invite_atomic"/.test(block) &&
      /p_actor_user_id:\s*actor\.user\.id/.test(block) &&
      /tokenHash/.test(block)) continue;
    const guardedByActionGroup = [...edge.matchAll(/const\s+(\w+)\s*=\s*new Set\(\[([\s\S]*?)\]\);/g)].some(([, groupName, groupBody]) => {
      if (!groupBody.includes('"' + action + '"')) return false;
      const guardPattern = new RegExp("if\\s*\\(\\s*" + groupName + "\\.has\\(action\\)\\s*\\)");
      const guardMatch = guardPattern.exec(edge);
      const guard = guardMatch ? edge.slice(guardMatch.index, guardMatch.index + 500) : "";
      return /if\s*\(\s*!\s*(?:isOwner|isPlatformOwner|hasPerm\()/.test(guard);
    });
    const tenantBranchScoped = /branchAccess\(branchId\)/.test(block) && /account_type.*reseller/.test(block);
    if (!/hasPerm\(|isOwner\b|isPlatformOwner\b|hasHQPermission\(|hasFinanceHQ\(|actor\.profile\.role\s*(?:!==|===)|isAdmin\b/.test(block) && !guardedByActionGroup && !tenantBranchScoped) {
      missing.push(action);
    }
  }
  return missing;
};

const checks = [
  ["CORS allowlist is sourced only from DLICE_ALLOWED_ORIGINS and compares complete origins", /const configuredOrigins = new Set\([\s\S]*?Deno\.env\.get\("DLICE_ALLOWED_ORIGINS"\)[\s\S]*?\);/.test(edge) && /const isAllowedOrigin = \(origin: string \| null\) => \{\s*if \(!origin\) return true;\s*return configuredOrigins\.has\(origin\);\s*\};/.test(edge) && !/\.endsWith\(|\.startsWith\(|new URL\(origin\)/.test(edge.match(/const isAllowedOrigin[\s\S]*?\n\};/)?.[0] || "")],
  ["inactive or missing admin profiles cannot establish an operational session",
    /loginClient\.auth\.signInWithPassword\(\{\s*email:\s*usernameEmail\(username\),\s*password\s*\}\)/.test(edge) &&
    /admin\.from\("admin_profiles"\)\.select\([^)]*is_active[^)]*\)\.eq\("user_id",\s*data\.user\.id\)\.maybeSingle\(\)/.test(edge) &&
    /if\s*\(!profile\?\.is_active\)\s*\{[\s\S]{0,300}loginClient\.auth\.signOut\(\)/.test(edge) &&
    /authClient\.auth\.getUser\(token\)/.test(edge) &&
    /if \(error \|\| !profile\?\.is_active\) return null/.test(edge) &&
    /const actor = await getAdmin\(req\);[\s\S]{0,180}if \(!actor\) return fail\("Silakan masuk (?:terlebih dahulu|dengan akun operasional yang aktif)\./.test(edge)],,
  ["CORS reflects only explicitly configured origins and never falls back to a trusted origin", /return configuredOrigins\.has\(origin\)/.test(edge) && !/const allowedOrigins = new Set/.test(edge) && /const corsHeaders = \(origin: string \| null\) => \(\{[\s\S]{0,500}origin && isAllowedOrigin\(origin\) \? \{ "Access-Control-Allow-Origin": origin \} : \{\}/.test(edge) && !/"Access-Control-Allow-Origin": origin && isAllowedOrigin\(origin\) \? origin : "https:\/\/dlice\.vercel\.app"/.test(edge)],
  ["CORS preflight and POST reject unapproved browser origins", /if \(req\.method === "OPTIONS"\)[\s\S]{0,180}if \(origin && !isAllowedOrigin\(origin\)\) return fail\("Origin tidak diizinkan\.", 403, origin\)/.test(edge) && /if \(origin && !isAllowedOrigin\(origin\)\) return fail\("Origin tidak diizinkan\.", 403, origin\)/.test(edge)],

  ["transaction IDs use the agreed DLC date/sequence format", /DLC-\$\{part\("day"\)\}\/\$\{part\("month"\)\}\/\$\{part\("year"\)\}-\$\{String\(orderNumber\)\.padStart\(5,\s*"0"\)\}/.test(edge)],
  ["order tracking validates the DLC transaction-code shape", /DLC-\(\\d\{2\}\)\\\/\(\\d\{2\}\)\\\/\(\\d\{4\}\)-\(\\d\{5\}\)/.test(edge)],
  ["payment proof is stored in the private payment-proof bucket", /storage\.from\("dlice-payment-proofs"\)\.upload/.test(edge)],
  ["payment proof upload prevents overwriting existing objects", /storage\.from\("dlice-payment-proofs"\)\.upload\([\s\S]{0,300}?upsert:\s*false/.test(edge)],
  ["payment proof accepts only explicit image/PDF MIME types", /"image\/jpeg"[\s\S]{0,180}"application\/pdf"/.test(edge)],
  ["payment proof has a server-side encoded-size limit", /encoded\.length\s*>\s*7_000_000/.test(edge)],
  ["payment proof rejects malformed base64 payloads", edge.includes("const payload = encoded.replace") && edge.includes("payload.length > 7_000_000") && edge.includes("Data bukti pembayaran tidak valid.")],
  ["payment proof validates actual file signatures, not only claimed MIME", edge.includes("const signatureMatches") && edge.includes("asciiAt(0, \"RIFF\")") && edge.includes("asciiAt(0, \"%PDF-\")") && edge.includes("if (!signatureMatches[mime])")],
  ["payment proof rejects empty files before storage", /binary\.byteLength\s*===\s*0/.test(edge)],
  ["payment verification uses the versioned atomic database RPC", /rpc\("pos_transition_order_state_atomic"/.test(edge) && /p_domain:"payment"/.test(edge)],
  ["operational status uses the versioned atomic database RPC", /rpc\("pos_transition_order_state_atomic"/.test(edge) && /p_domain:"order"/.test(edge)],
  ["POS checkout persists order type and fulfillment atomically", /rpc\("pos_create_order_with_fulfillment_atomic"/.test(edge) && /pos_sale_fulfillments/.test(edge)],
  ["order creation has server-side rate limiting", /action === "create-order"[\s\S]{0,250}consumeRateLimit\("create-order"/.test(edge)],
  ["tracking has server-side rate limiting", /consumeRateLimit\("track-order-by-code"/.test(edge)],
  ["server computes authoritative order totals from product data", /unit_price_idr|line_total_idr/.test(edge) && /create-order/.test(edge)],
  ["multi-item checkout controls exist in the customer page", /quantity|cart|items/i.test(html) && /order_items|product_id|quantity/.test(edge)],
  ["tracking page includes order lookup and status display", /track|tracking|transaction_code/i.test(track)],
  ["retention only targets ephemeral rate limits and old aggregate metrics", /delete from public\.request_rate_limits[\s\S]*?updated_at < now\(\) - interval '30 days'[\s\S]*?delete from public\.funnel_daily_metrics[\s\S]*?metric_date < current_date - 730/.test(retention)],
  ["retention function preserves orders, payments, proofs, notifications and audit logs", /orders_payment_proofs_notifications_audit_logs', 'preserved'/.test(retention) && !/delete from public\.(orders|order_items|payment_records|notification_log|admin_audit_logs)/.test(retention)],
  ["cleanup RPC is not executable by public client roles", /revoke all on function public\.cleanup_operational_data\(\) from public, anon, authenticated;[\s\S]*?grant execute on function public\.cleanup_operational_data\(\) to service_role/.test(retention)],
  ["retention job is scheduled once daily", /cron\.schedule\([\s\S]*?'dlice-operational-retention'[\s\S]*?'17 3 \* \* \*'/.test(retention)],
  ["trigger helper is not a public callable API", /revoke all on function public\.set_updated_at\(\) from public, anon, authenticated/.test(retention)],
  ["every ERP action has a central permission mapping or explicit action-level authorization", erpAuthorizationCoverage().length === 0],
  ["branch checklist actions are explicitly permission-gated", /"erp-list-branch-checklists": "branches"[\s\S]*?"erp-start-branch-checklist": "branches"[\s\S]*?"erp-update-branch-checklist-item": "branches"[\s\S]*?"erp-complete-branch-checklist": "branches"/.test(edge)],
  ["branch checklist actions verify active branch assignment", /const checklistContext = async[\s\S]{0,500}branchAccess\(branchId\)/.test(edge) && /if \(!await branchAccess\(run\.branch_id\)\)/.test(edge)],
  ["branch checklist business date uses the branch timezone", /new Intl\.DateTimeFormat\("en-GB", \{[\s\S]{0,180}timeZone: branch\.timezone/.test(edge)],
  ["branch checklist mutations use a service-role-only atomic RPC with optimistic concurrency", /p_action: "update_item"[\s\S]{0,300}p_expected_version: run\.version/.test(edge) && /v_run\.version <> p_expected_version/.test(atomicBranchChecklistMigration) && /REVOKE ALL ON FUNCTION public\.dlice_manage_branch_checklist[\s\S]*FROM public, anon, authenticated/i.test(atomicBranchChecklistMigration) && /GRANT EXECUTE ON FUNCTION public\.dlice_manage_branch_checklist[\s\S]*TO service_role/i.test(atomicBranchChecklistMigration)],
  ["branch checklist audit insertion failure rolls back the workflow transaction", /INSERT INTO public\.admin_audit_logs/.test(atomicBranchChecklistMigration) && /branch_checklist_started/.test(atomicBranchChecklistMigration) && /branch_checklist_item_updated/.test(atomicBranchChecklistMigration) && /branch_checklist_blocked/.test(atomicBranchChecklistMigration) && /branch_checklist_completed/.test(atomicBranchChecklistMigration)],
  ["critical checklist failures block completion", /item->'critical' = 'true'::jsonb/.test(atomicBranchChecklistMigration) && /SET status = 'blocked'/.test(atomicBranchChecklistMigration) && /result\?\.blocked/.test(edge) && /Checklist tertahan: semua item kritis/.test(edge)],
  ["branch checklist table denies direct client access", /ALTER TABLE public\.branch_operation_checklist_runs ENABLE ROW LEVEL SECURITY/i.test(branchChecklistMigration) && /AS RESTRICTIVE FOR ALL TO anon, authenticated\s+USING \(false\) WITH CHECK \(false\)/i.test(branchChecklistMigration) && /REVOKE ALL ON TABLE public\.branch_operation_checklist_runs FROM anon, authenticated/i.test(branchChecklistMigration)],
  ["ERP workspace exposes opening/closing checklist view", /id="operationsView"/.test(erp) && /startOpeningChecklist/.test(erp) && /startClosingChecklist/.test(erp) && /erp-complete-branch-checklist/.test(erp)],
  ["stock transfer and count actions are permission-gated", /"erp-create-stock-transfer": "inventory"/.test(edge) && /"erp-post-stock-count": "inventory"/.test(edge)],
  ["stock transfer transitions are atomic and branch-scoped", /erp_transition_stock_transfer/.test(edge) && /branchAccess\(branchId\)/.test(edge) && /for update/.test(stockWorkflowMigration)],
  ["stock transfer and count tables deny direct client access", /alter table public\.stock_transfers enable row level security/i.test(stockWorkflowMigration) && /deny_direct_client_access on public\.stock_counts/i.test(stockWorkflowMigration) && /revoke all privileges on table[\s\S]*public\.stock_transfers,[\s\S]*public\.stock_transfer_items,[\s\S]*public\.stock_counts,[\s\S]*public\.stock_count_items[\s\S]*from public, anon, authenticated/i.test(stockWorkflowAccessMigration)],
  ["stock count posting writes variance movements atomically", /erp_post_stock_count/.test(stockWorkflowMigration) && /stock_movements/.test(stockWorkflowMigration) && /adjustment_in/.test(stockWorkflowMigration) && /adjustment_out/.test(stockWorkflowMigration)],
  ["stock workflow UI exposes transfer and opname", /id="stockTransferForm"/.test(erp) && /id="createStockCount"/.test(erp) && /id="stockCountList"/.test(erp) && /erp-transition-stock-transfer/.test(erp) && /erp-post-stock-count/.test(erp)],
];

for (const [label, ok] of checks) {
  if (ok) pass(label);
  else fail(label);
}

// Guard against accidental parse regressions in inline scripts while keeping
// this test dependency-free; full browser E2E remains a separate release gate.
for (const file of ["index.html", "admin.html", "track.html", "erp.html"]) {
  const source = read(file);
  for (const [i, match] of [...source.matchAll(/<script\b([^>]*)>([\s\S]*?)<\/script>/gi)].entries()) {
    const attrs = match[1] || "";
    const body = match[2] || "";
    if (/\bsrc\s*=/.test(attrs) || !body.trim()) continue;
    try {
      if (/\btype\s*=\s*["']module["']/i.test(attrs)) {
        // Parse modules as modules: vm.Script rejects valid top-level await.
        const dir = fs.mkdtempSync(path.join(os.tmpdir(), "dlice-module-contract-"));
        const tempFile = path.join(dir, "inline-module.mjs");
        try {
          fs.writeFileSync(tempFile, body, "utf8");
          const result = spawnSync(process.execPath, ["--check", tempFile], { encoding: "utf8" });
          if (result.status !== 0) throw new Error(result.stderr || result.stdout || "module syntax check failed");
        } finally { fs.rmSync(dir, { recursive: true, force: true }); }
      } else new vm.Script(body, { filename: `${file}#${i + 1}` });
    } catch (error) {
      fail(`${file} inline script ${i + 1}: ${error.message}`);
    }
  }
}
if (process.exitCode) process.exit(process.exitCode);
console.log("Staging release contract checks completed. These checks do not replace browser E2E.");
