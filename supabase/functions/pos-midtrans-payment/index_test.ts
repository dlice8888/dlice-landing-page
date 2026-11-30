import { assertEquals } from "https://deno.land/std@0.224.0/assert/mod.ts";
import { retiredResponse } from "./index.ts";

Deno.test("OPTIONS is accepted only for configured staging origins", async () => {
  const allowed = retiredResponse("https://staging.dlice.example", "OPTIONS");
  assertEquals(allowed.status, 204);
  assertEquals(allowed.headers.get("Access-Control-Allow-Origin"), null);
});

Deno.test("unconfigured origins fail closed", async () => {
  const denied = retiredResponse("https://attacker.example", "POST");
  assertEquals(denied.status, 403);
  assertEquals(denied.headers.get("Access-Control-Allow-Origin"), null);
});

Deno.test("all non-preflight methods return an explicit retirement response", async () => {
  for (const method of ["GET", "POST", "PUT", "PATCH", "DELETE"]) {
    const response = retiredResponse(null, method);
    assertEquals(response.status, 410);
    const body = await response.json();
    assertEquals(body.code, "POS_MIDTRANS_CREATION_RETIRED");
  }
});
