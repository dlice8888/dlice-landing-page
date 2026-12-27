// Retired staging endpoint. The separate midtrans-pos-webhook remains active
// to process verified historical provider events until legacy dispositions close.
import { retiredResponse } from "./retired.ts";

Deno.serve((req: Request) => retiredResponse(req.headers.get("Origin"), req.method));
