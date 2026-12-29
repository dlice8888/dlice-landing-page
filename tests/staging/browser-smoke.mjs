#!/usr/bin/env node
/**
 * Staging browser smoke: desktop + mobile ERP preview shell (no authentication).
 * Does not submit credentials or mutate ERP data.
 * Required: PREVIEW_URL (must be the staging Vercel Preview, never production).
 */
import { chromium, devices } from "playwright";
import { mkdir } from "node:fs/promises";
import assert from "node:assert/strict";

const base = process.env.PREVIEW_URL?.replace(/\/$/, "");
if (!base) {
  console.error("BLOCKED: PREVIEW_URL is required.");
  process.exit(2);
}
const parsed = new URL(base);
if (!parsed.hostname.endsWith(".vercel.app") || ["dlice.vercel.app", "dlice-landing-page.vercel.app"].includes(parsed.hostname)) {
  console.error("REFUSED: PREVIEW_URL must be a Vercel Preview host, not production.");
  process.exit(2);
}

const browser = await chromium.launch({ headless: true });
const bypassSecret = process.env.VERCEL_AUTOMATION_BYPASS_SECRET;
const results = [];
const runtimeDiagnostics = { console_errors: [], page_errors: [], failed_requests: [], http_errors: [], expected_fail_closed_denials: [] };
await mkdir("artifacts/ui-ux", { recursive: true });
async function configurePage(page) {
  page.on("console", message => {
    if (message.type() !== "error") return;
    const text = message.text();
    if (/server responded with a status of 423/i.test(text)) return; // HTTP diagnostics classify 423 by endpoint, action, body and CORS below.
    runtimeDiagnostics.console_errors.push(text.slice(0, 300));
  });
  page.on("pageerror", error => runtimeDiagnostics.page_errors.push(String(error.message).slice(0, 300)));
  page.on("response", async response => {
    if (response.status() < 400) return;
    const request = response.request();
    const url = new URL(response.url());
    if (response.status() === 423 && request.method() === "POST" && url.pathname === "/functions/v1/dlice-orders") {
      let payload = {};
      let body = {};
      try { payload = request.postDataJSON() || {}; } catch {}
      try { body = await response.json(); } catch {}
      const protectedActions = new Set(["list-online-branches", "list-products", "create-order"]);
      const expectedMessage = typeof body.error === "string" && /routing tenant dan isolasi katalog\/pesanan terverifikasi/i.test(body.error);
      if (protectedActions.has(payload.action) && expectedMessage && response.headers()["access-control-allow-origin"] === parsed.origin) {
        runtimeDiagnostics.expected_fail_closed_denials.push({
          status: response.status(), action: payload.action, url: response.url().slice(0, 500),
          reason: "PUBLIC_TENANT_ROUTING_RELEASED=false; deny-by-design",
        });
        return;
      }
    }
    runtimeDiagnostics.http_errors.push({ status: response.status(), method: request.method(), url: response.url().slice(0, 500) });
  });
  page.on("requestfailed", request => runtimeDiagnostics.failed_requests.push(`${request.method()} ${request.url()} ${request.failure()?.errorText || ""}`.slice(0, 400)));
  if (bypassSecret) {
    await page.route("**/*", async route => {
      const requestUrl = new URL(route.request().url());
      const headers = { ...route.request().headers() };
      // Vercel's bypass credential is scoped to the Preview origin. Never leak it to
      // Supabase or third-party font/CDN requests, where it breaks CORS preflight.
      delete headers["x-vercel-protection-bypass"];
      if (requestUrl.origin === parsed.origin) headers["x-vercel-protection-bypass"] = bypassSecret;
      await route.continue({ headers });
    });
  }
}
async function assertNotVercelProtection(page) {
  const title = await page.title().catch(() => "");
  if (/login\s*[–-]\s*vercel/i.test(title)) {
    throw new Error("BLOCKED: Vercel Deployment Protection intercepted Preview. Configure Actions secret VERCEL_AUTOMATION_BYPASS_SECRET.");
  }
}
async function assertPreviewOnlyWorkspace(page, label) {
  const visibleViews = await page.locator('#app section[id$="View"]:visible').evaluateAll(nodes => nodes.map(node => node.id));
  assert.deepEqual(visibleViews, [], `${label} preview exposes operational ERP views: ${visibleViews.join(", ")}`);
  const liveProcurementControls = await page.locator("#supplierOwnershipPanel:visible, #receiptForm:visible").count();
  assert.equal(liveProcurementControls, 0, `${label} preview exposes live supplier ownership or receiving controls`);
}

async function check(label, run) {
  try {
    await run();
    results.push({ label, status: "PASS" });
    console.log("PASS", label);
  } catch (error) {
    const message = error instanceof Error ? error.message : String(error);
    const status = message.startsWith("BLOCKED:") ? "BLOCKED" : "FAIL";
    results.push({ label, status });
    console.error(status, label, message);
  }
}

try {
  const desktop = await browser.newPage({ viewport: { width: 1440, height: 900 } });
  await configurePage(desktop);
  await check("BROWSER-DESKTOP-ERP-LOAD", async () => {
    const response = await desktop.goto(`${base}/erp.html`, { waitUntil: "domcontentloaded", timeout: 45000 });
    assert.ok(response && response.status() < 400, `HTTP ${response?.status()}`);
    await assertNotVercelProtection(desktop);
    assert.match(await desktop.title(), /D’Lice.*Operasional.*POS/i);
    await desktop.locator("#previewPosition").waitFor({ state: "visible", timeout: 15000 });
    assert.equal(await desktop.locator("#previewPosition").isEnabled(), true);
    const selectorLabel = await desktop.locator("#previewPosition").evaluate(el => ({ label: el.getAttribute("aria-label"), labelledBy: el.getAttribute("aria-labelledby"), id: el.id }));
    assert.ok(selectorLabel.label || selectorLabel.labelledBy || await desktop.locator(`label[for="${selectorLabel.id}"]`).count(), "desktop jobdesk selector must have an accessible name");
    assert.ok(await desktop.locator("#previewPosition option").count() >= 15, "canonical jobdesk preview options are missing");
    assert.equal(await desktop.locator("#previewPosition").inputValue(), "owner");
    await desktop.locator("#previewModeNotice").waitFor({ state: "visible" });
    await desktop.locator("#previewWorkspacePanel").waitFor({ state: "visible" });
    await assertPreviewOnlyWorkspace(desktop, "Owner desktop");
    await desktop.screenshot({ path: "artifacts/ui-ux/erp-owner-desktop.png", fullPage: true });
    await desktop.getByRole("link", { name: "Halaman Login" }).waitFor({ state: "visible" });
    assert.equal(await desktop.locator("#username").count(), 0, "ERP preview must not embed the separate Login page");
    const overflow = await desktop.evaluate(() => document.documentElement.scrollWidth > window.innerWidth);
    assert.equal(overflow, false, "unexpected horizontal overflow at 1440px");
    const headingCount = await desktop.getByRole("heading").count();
    assert.ok(headingCount > 0, "ERP workspace must expose semantic headings");
  });

  const mobile = await browser.newPage({ ...devices["Pixel 7"] });
  await configurePage(mobile);
  await check("BROWSER-MOBILE-ERP-LOAD", async () => {
    const response = await mobile.goto(`${base}/erp.html`, { waitUntil: "domcontentloaded", timeout: 45000 });
    assert.ok(response && response.status() < 400, `HTTP ${response?.status()}`);
    await assertNotVercelProtection(mobile);
    await mobile.locator("#previewPosition").waitFor({ state: "visible", timeout: 15000 });
    await mobile.locator("#previewPosition").selectOption("cashier");
    await mobile.locator("#previewWorkspacePanel").waitFor({ state: "visible" });
    await assertPreviewOnlyWorkspace(mobile, "Cashier mobile");
    assert.equal(await mobile.locator("#previewPosition").inputValue(), "cashier");
    await mobile.locator("#previewWorkspacePanel .preview-position-meta strong").waitFor({ state: "visible" });
    const selectedPositionLabel = await mobile.locator("#previewWorkspacePanel .preview-position-meta strong").textContent();
    assert.ok(
      (selectedPositionLabel || "").includes("Kasir / POS") || (selectedPositionLabel || "").includes("Cashier / POS"),
      `unexpected localized position label: ${selectedPositionLabel}`,
    );
    assert.equal(await mobile.locator("#username").count(), 0, "ERP preview must not embed the separate Login page");
    const viewport = await mobile.evaluate(() => ({ width: window.innerWidth, scrollWidth: document.documentElement.scrollWidth }));
    assert.ok(viewport.width > 0);
    assert.ok(viewport.scrollWidth <= viewport.width + 1, `horizontal overflow: ${JSON.stringify(viewport)}`);
    const tapTarget = await mobile.locator("#previewPosition").evaluate((el) => {
      const r = el.getBoundingClientRect();
      return { width: r.width, height: r.height };
    });
    assert.ok(tapTarget.height >= 40, `jobdesk selector target too small: ${JSON.stringify(tapTarget)}`);
    const mobileLabel = await mobile.locator("#previewPosition").evaluate(el => ({ label: el.getAttribute("aria-label"), labelledBy: el.getAttribute("aria-labelledby"), id: el.id }));
    assert.ok(mobileLabel.label || mobileLabel.labelledBy || await mobile.locator(`label[for="${mobileLabel.id}"]`).count(), "mobile jobdesk selector must have an accessible name");
    await mobile.screenshot({ path: "artifacts/ui-ux/erp-cashier-mobile.png", fullPage: true });
  });

  await check("BROWSER-MOBILE-KITCHEN-WORKSPACE", async () => {
    await mobile.locator("#previewPosition").selectOption("kitchen_lead");
    const label = await mobile.locator("#previewWorkspacePanel .preview-position-meta strong").textContent();
    assert.match(label || "", /(Kitchen|Dapur).*?(Production|Produksi).*Lead/, `unexpected kitchen role: ${label}`);
    await mobile.locator('#mobileNav [data-view="production"]').click();
    const title = await mobile.locator("#previewWorkspacePanel h2").first().textContent();
    assert.ok((title || "").includes("Produksi & KDS"), `unexpected kitchen workspace: ${title}`);
    await assertPreviewOnlyWorkspace(mobile, "Kitchen mobile");
    const viewport = await mobile.evaluate(() => ({ width: window.innerWidth, scrollWidth: document.documentElement.scrollWidth }));
    assert.ok(viewport.scrollWidth <= viewport.width + 1, `kitchen workspace horizontal overflow: ${JSON.stringify(viewport)}`);
    await mobile.screenshot({ path: "artifacts/ui-ux/erp-kitchen-lead-mobile.png", fullPage: true });
  });

  await check("BROWSER-MOBILE-INVENTORY-WORKSPACE", async () => {
    await mobile.locator("#previewPosition").selectOption("inventory_controller");
    const label = await mobile.locator("#previewWorkspacePanel .preview-position-meta strong").textContent();
    assert.match(label || "", /(Inventory|Persediaan).*Controller/, `unexpected inventory role: ${label}`);
    await mobile.locator('#mobileNav [data-view="inventory"]').click();
    const title = await mobile.locator("#previewWorkspacePanel h2").first().textContent();
    assert.ok((title || "").includes("Persediaan & gudang"), `unexpected inventory workspace: ${title}`);
    await assertPreviewOnlyWorkspace(mobile, "Inventory mobile");
    const viewport = await mobile.evaluate(() => ({ width: window.innerWidth, scrollWidth: document.documentElement.scrollWidth }));
    assert.ok(viewport.scrollWidth <= viewport.width + 1, `inventory workspace horizontal overflow: ${JSON.stringify(viewport)}`);
    await mobile.screenshot({ path: "artifacts/ui-ux/erp-inventory-controller-mobile.png", fullPage: true });
  });

  await check("BROWSER-DESKTOP-CASHIER-WORKSPACE", async () => {
    await desktop.locator("#previewPosition").selectOption("cashier");
    await desktop.locator('#desktopNav [data-view="pos"]').click();
    const title = await desktop.locator("#previewWorkspacePanel h2").first().textContent();
    assert.match(title || "", /POS|Kasir|Point of Sale/i, `unexpected cashier workspace: ${title}`);
    const viewport = await desktop.evaluate(() => ({ width: window.innerWidth, scrollWidth: document.documentElement.scrollWidth }));
    assert.ok(viewport.scrollWidth <= viewport.width + 1, `desktop cashier horizontal overflow: ${JSON.stringify(viewport)}`);
    await desktop.screenshot({ path: "artifacts/ui-ux/erp-cashier-desktop.png", fullPage: true });
  });

  await check("BROWSER-DESKTOP-KITCHEN-WORKSPACE", async () => {
    await desktop.locator("#previewPosition").selectOption("kitchen_lead");
    await desktop.locator('#desktopNav [data-view="production"]').click();
    const title = await desktop.locator("#previewWorkspacePanel h2").first().textContent();
    assert.match(title || "", /Produksi|Production/i, `unexpected desktop kitchen workspace: ${title}`);
    const viewport = await desktop.evaluate(() => ({ width: window.innerWidth, scrollWidth: document.documentElement.scrollWidth }));
    assert.ok(viewport.scrollWidth <= viewport.width + 1, `desktop kitchen horizontal overflow: ${JSON.stringify(viewport)}`);
    await desktop.screenshot({ path: "artifacts/ui-ux/erp-kitchen-lead-desktop.png", fullPage: true });
  });

  await check("BROWSER-DESKTOP-INVENTORY-WORKSPACE", async () => {
    await desktop.locator("#previewPosition").selectOption("inventory_controller");
    await desktop.locator('#desktopNav [data-view="inventory"]').click();
    const title = await desktop.locator("#previewWorkspacePanel h2").first().textContent();
    assert.match(title || "", /Persediaan|Inventory/i, `unexpected desktop inventory workspace: ${title}`);
    const viewport = await desktop.evaluate(() => ({ width: window.innerWidth, scrollWidth: document.documentElement.scrollWidth }));
    assert.ok(viewport.scrollWidth <= viewport.width + 1, `desktop inventory horizontal overflow: ${JSON.stringify(viewport)}`);
    await desktop.screenshot({ path: "artifacts/ui-ux/erp-inventory-controller-desktop.png", fullPage: true });
  });

  const procurement = await browser.newPage({ viewport: { width: 1440, height: 900 } });
  await configurePage(procurement);
  await check("BROWSER-DESKTOP-PROCUREMENT-WORKSPACE", async () => {
    const response = await procurement.goto(`${base}/erp.html`, { waitUntil: "domcontentloaded", timeout: 45000 });
    assert.ok(response && response.status() < 400, `HTTP ${response?.status()}`);
    await assertNotVercelProtection(procurement);
    await procurement.locator("#previewPosition").waitFor({ state: "visible", timeout: 15000 });
    await procurement.locator("#previewPosition").selectOption("procurement_officer");
    const label = await procurement.locator("#previewWorkspacePanel .preview-position-meta strong").textContent();
    assert.match(label || "", /(Procurement|Pengadaan).*?(Purchasing|Pengadaan)/, `unexpected procurement role: ${label}`);
    await procurement.locator('#desktopNav [data-view="purchasing"]').click();
    const title = await procurement.locator("#previewWorkspacePanel h2").first().textContent();
    assert.ok((title || "").includes("Purchasing") || (title || "").includes("Pengadaan"), `unexpected procurement workspace: ${title}`);
    await assertPreviewOnlyWorkspace(procurement, "Procurement desktop");
    const overflow = await procurement.evaluate(() => document.documentElement.scrollWidth > window.innerWidth);
    assert.equal(overflow, false, "procurement workspace has horizontal overflow at desktop width");
    await procurement.screenshot({ path: "artifacts/ui-ux/erp-procurement-desktop.png", fullPage: true });
  });

  await check("BROWSER-MOBILE-PROCUREMENT-WORKSPACE", async () => {
    await mobile.locator("#previewPosition").selectOption("procurement_officer");
    const label = await mobile.locator("#previewWorkspacePanel .preview-position-meta strong").textContent();
    assert.match(label || "", /(Procurement|Pengadaan).*?(Purchasing|Pengadaan)/, `unexpected mobile procurement role: ${label}`);
    await mobile.locator('#mobileNav [data-view="purchasing"]').click();
    const title = await mobile.locator("#previewWorkspacePanel h2").first().textContent();
    assert.match(title || "", /Purchasing|Pengadaan/i, `unexpected mobile procurement workspace: ${title}`);
    const viewport = await mobile.evaluate(() => ({ width: window.innerWidth, scrollWidth: document.documentElement.scrollWidth }));
    assert.ok(viewport.scrollWidth <= viewport.width + 1, `mobile procurement horizontal overflow: ${JSON.stringify(viewport)}`);
    await mobile.screenshot({ path: "artifacts/ui-ux/erp-procurement-mobile.png", fullPage: true });
  });

  await check("BROWSER-PUBLIC-TENANT-ROUTING-FAIL-CLOSED", async () => {
    // Exercise the protected read-only catalog action explicitly. UI rendering is
    // not required to call this endpoint, so relying on incidental page traffic
    // would make the security acceptance probe nondeterministic.
    const response = await desktop.request.post("https://higoadrzxnhzbbwhdbmh.supabase.co/functions/v1/dlice-orders", {
      headers: { origin: parsed.origin, "content-type": "application/json" },
      data: { action: "list-products" },
      timeout: 20000,
    });
    let body = {};
    try { body = await response.json(); } catch {}
    const responseHeaders = response.headers();
    const expectedMessage = typeof body.error === "string" && /routing tenant dan isolasi katalog\/pesanan terverifikasi/i.test(body.error);
    assert.equal(response.status(), 423, `expected fail-closed HTTP 423, received ${response.status()}`);
    assert.ok(expectedMessage, "423 response did not carry the expected tenant-routing fail-closed reason");
    assert.equal(responseHeaders["access-control-allow-origin"], parsed.origin, "CORS origin must be restricted to the exact Staging Preview");
    runtimeDiagnostics.expected_fail_closed_denials.push({
      status: response.status(), action: "list-products",
      url: "https://higoadrzxnhzbbwhdbmh.supabase.co/functions/v1/dlice-orders",
      reason: "PUBLIC_TENANT_ROUTING_RELEASED=false; deny-by-design",
    });
    assert.ok(runtimeDiagnostics.expected_fail_closed_denials.length > 0);
  });

  const homepage = await browser.newPage({ viewport: { width: 390, height: 844 } });
  await configurePage(homepage);
  await check("BROWSER-MOBILE-HOMEPAGE", async () => {
    const response = await homepage.goto(base, { waitUntil: "domcontentloaded", timeout: 45000 });
    assert.ok(response && response.status() < 400, `HTTP ${response?.status()}`);
    await assertNotVercelProtection(homepage);
    assert.match(await homepage.title(), /D’Lice/i);
    const overflow = await homepage.evaluate(() => document.documentElement.scrollWidth > window.innerWidth + 1);
    assert.equal(overflow, false, "homepage has horizontal overflow at mobile width");
    await homepage.screenshot({ path: "artifacts/ui-ux/landing-mobile.png", fullPage: true });
  });
} finally {
  await browser.close();
}

const failed = results.filter((x) => x.status === "FAIL");
const uiUxReport = { schema_version: 1, preview_host: parsed.hostname, checks: results, diagnostics: runtimeDiagnostics, summary: { passed: results.filter(x => x.status === "PASS").length, failed: failed.length, blocked: results.filter(x => x.status === "BLOCKED").length }, visual_validation: { desktop_viewport: "1440x900", mobile_viewports: ["Pixel 7", "390x844"], roles: ["owner","cashier","kitchen_lead","inventory_controller","procurement_officer"], checks: ["horizontal_overflow", "semantic_headings", "accessible_jobdesk_selector_name", "mobile_touch_target", "role_switch_interaction", "domain_workspace_rendering", "http_status", "deployment_protection"] } };
await (await import("node:fs/promises")).writeFile("artifacts/ui-ux/ui-ux-validation.json", JSON.stringify(uiUxReport, null, 2) + "\n");
if (runtimeDiagnostics.console_errors.length || runtimeDiagnostics.page_errors.length || runtimeDiagnostics.http_errors.length) { console.error("FAIL browser runtime diagnostics", JSON.stringify(runtimeDiagnostics)); process.exitCode = 1; }
const blocked = results.filter((x) => x.status === "BLOCKED");
console.log(`Browser summary: ${results.filter((x) => x.status === "PASS").length} PASS, ${failed.length} FAIL, ${blocked.length} BLOCKED.`);
if (failed.length) process.exit(1);
if (!results.length || blocked.length) process.exit(2);
