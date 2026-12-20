#!/usr/bin/env node
/**
 * Staging browser smoke: desktop + mobile responsive/login shell.
 * Does not submit credentials or mutate ERP data.
 * Required: PREVIEW_URL (must be the staging Vercel Preview, never production).
 */
import { chromium, devices } from "playwright";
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
async function configurePage(page) {
  if (bypassSecret) await page.setExtraHTTPHeaders({ "x-vercel-protection-bypass": bypassSecret });
}
async function assertNotVercelProtection(page) {
  const title = await page.title().catch(() => "");
  if (/login\s*[–-]\s*vercel/i.test(title)) {
    throw new Error("BLOCKED: Vercel Deployment Protection intercepted Preview. Configure Actions secret VERCEL_AUTOMATION_BYPASS_SECRET.");
  }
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
    await desktop.locator("#username").waitFor({ state: "visible", timeout: 15000 });
    await desktop.locator("#password").waitFor({ state: "visible" });
    assert.equal(await desktop.locator("#username").getAttribute("autocomplete"), "username");
    assert.equal(await desktop.locator("#password").getAttribute("type"), "password");
    const overflow = await desktop.evaluate(() => document.documentElement.scrollWidth > window.innerWidth);
    assert.equal(overflow, false, "unexpected horizontal overflow at 1440px");
  });

  const mobile = await browser.newPage({ ...devices["Pixel 7"] });
  await configurePage(mobile);
  await check("BROWSER-MOBILE-ERP-LOAD", async () => {
    const response = await mobile.goto(`${base}/erp.html`, { waitUntil: "domcontentloaded", timeout: 45000 });
    assert.ok(response && response.status() < 400, `HTTP ${response?.status()}`);
    await assertNotVercelProtection(mobile);
    await mobile.locator("#username").waitFor({ state: "visible", timeout: 15000 });
    await mobile.locator("#password").waitFor({ state: "visible" });
    const viewport = await mobile.evaluate(() => ({ width: window.innerWidth, scrollWidth: document.documentElement.scrollWidth }));
    assert.ok(viewport.width > 0);
    assert.ok(viewport.scrollWidth <= viewport.width + 1, `horizontal overflow: ${JSON.stringify(viewport)}`);
    const tapTarget = await mobile.locator("button:visible").first().evaluate((el) => {
      const r = el.getBoundingClientRect();
      return { width: r.width, height: r.height };
    });
    assert.ok(tapTarget.height >= 40, `first button target too small: ${JSON.stringify(tapTarget)}`);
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
  });
  // Responsive regression matrix for the reviewed candidate. These checks cover
  // unauthenticated shell geometry only; authenticated role dashboards require
  // the separate credentialed acceptance workflow.
  for (const width of [320, 360, 390, 430, 768, 820, 1024, 1280, 1440]) {
    const page = await browser.newPage({ viewport: { width, height: width < 600 ? 844 : 900 } });
    await configurePage(page);
    await check(`BROWSER-ERP-RESPONSIVE-${width}`, async () => {
      const response = await page.goto(`${base}/erp.html`, { waitUntil: "domcontentloaded", timeout: 45000 });
      assert.ok(response && response.status() < 400, `HTTP ${response?.status()}`);
      await assertNotVercelProtection(page);
      await page.locator("#username").waitFor({ state: "visible", timeout: 15000 });
      const geometry = await page.evaluate(() => {
        const visible = (el) => {
          const r = el.getBoundingClientRect();
          const s = getComputedStyle(el);
          return s.display !== "none" && s.visibility !== "hidden" && r.width > 0 && r.height > 0;
        };
        const rect = (el) => {
          const r = el.getBoundingClientRect();
          return { left: r.left, right: r.right, top: r.top, bottom: r.bottom };
        };
        const controls = [...document.querySelectorAll("button:visible, input:visible")].filter(visible);
        const boxes = controls.map(rect);
        const overlaps = [];
        for (let i = 0; i < boxes.length; i++) for (let j = i + 1; j < boxes.length; j++) {
          const a = boxes[i], b = boxes[j];
          if (Math.min(a.right, b.right) - Math.max(a.left, b.left) > 2 &&
              Math.min(a.bottom, b.bottom) - Math.max(a.top, b.top) > 2) overlaps.push([i, j]);
        }
        return {
          width: window.innerWidth,
          scrollWidth: document.documentElement.scrollWidth,
          controlCount: controls.length,
          overlappingControls: overlaps.length
        };
      });
      assert.ok(geometry.scrollWidth <= width + 1, `horizontal overflow: ${JSON.stringify(geometry)}`);
      assert.equal(geometry.overlappingControls, 0, `interactive controls overlap: ${JSON.stringify(geometry)}`);
    });
    await page.close();
  }

} finally {
  await browser.close();
}

const failed = results.filter((x) => x.status === "FAIL");
const blocked = results.filter((x) => x.status === "BLOCKED");
console.log(`Browser summary: ${results.filter((x) => x.status === "PASS").length} PASS, ${failed.length} FAIL, ${blocked.length} BLOCKED.`);
if (failed.length) process.exit(1);
if (!results.length || blocked.length) process.exit(2);
