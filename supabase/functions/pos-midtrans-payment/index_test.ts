const assertEquals = (actual: unknown, expected: unknown) => {
  if (actual !== expected) throw new Error(`Expected ${String(expected)}, received ${String(actual)}`);
};

Deno.env.set("DLICE_ALLOWED_ORIGINS", "https://staging.dlice.example");
const { retiredResponse } = await import("./retired.ts");

Deno.test("OPTIONS is accepted only for configured staging origins", () => {
  const allowed = retiredResponse("https://staging.dlice.example", "OPTIONS");
  assertEquals(allowed.status, 204);
  assertEquals(allowed.headers.get("Access-Control-Allow-Origin"), "https://staging.dlice.example");
});

Deno.test("unconfigured origins fail closed", () => {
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
