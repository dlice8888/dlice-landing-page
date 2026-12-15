import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const sql = await readFile(new URL("../../supabase/migrations/20261214123000_order_branch_failover_primary_preference.sql", import.meta.url), "utf8");

test("routing keeps the requested branch first but considers eligible alternatives", () => {
  assert.match(sql, /order by case when v_order\.branch_id is not null and a\.branch_id=v_order\.branch_id then 0 else 1 end, a\.priority asc,a\.branch_id/);
  assert.doesNotMatch(sql, /and \(v_order\.branch_id is null or a\.branch_id=v_order\.branch_id\)/);
  assert.match(sql, /a\.tenant_id=p_tenant_id and a\.is_active=true and p_postal_code=any\(a\.postal_codes\) and b\.status='active'/);
  assert.match(sql, /pos_actor_can_access_branch\(p_actor_user_id,p_tenant_id,a\.branch_id\)/);
  assert.match(sql, /primary_branch_unavailable_failover/);
  assert.match(sql, /postal_code_match_capacity_reserved/);
});

test("branch fallback reserves capacity under row locks and commits the selected branch atomically", () => {
  assert.match(sql, /pg_advisory_xact_lock/);
  assert.match(sql, /for update of o/);
  assert.match(sql, /for update;/);
  assert.match(sql, /reserved_count=reserved_count\+1/);
  assert.match(sql, /insert into public\.order_reservations/);
  assert.match(sql, /update public\.orders set branch_id=v_area\.branch_id/);
  assert.match(sql, /insert into public\.order_branch_routing_decisions/);
  assert.match(sql, /NO_ELIGIBLE_BRANCH_CAPACITY/);
  assert.match(sql, /revoke all on function public\.reserve_order_branch[\s\S]*?from public,anon,authenticated/);
  assert.match(sql, /grant execute on function public\.reserve_order_branch[\s\S]*?to service_role/);
});
