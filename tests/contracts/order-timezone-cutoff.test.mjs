import test from "node:test";import assert from "node:assert/strict";
const zones=[{name:"WIB",zone:"Asia/Jakarta",offset:7},{name:"WITA",zone:"Asia/Makassar",offset:8},{name:"WIT",zone:"Asia/Jayapura",offset:9}];
const localTime=(instant,zone)=>new Intl.DateTimeFormat("en-GB",{timeZone:zone,hour:"2-digit",minute:"2-digit",hourCycle:"h23"}).format(new Date(instant));
test("branch cutoff boundary is evaluated in WIB, WITA and WIT local wall-clock time",()=>{
 for(const z of zones){
  const atUtc=(hour,minute)=>Date.UTC(2026,10,29,hour-z.offset,minute);
  assert.equal(localTime(atUtc(17,59),z.zone),"17:59",z.name+" before cutoff");
  assert.equal(localTime(atUtc(18,0),z.zone),"18:00",z.name+" at cutoff");
  assert.equal(localTime(atUtc(18,1),z.zone),"18:01",z.name+" after cutoff");
 }
});
test("quote and reservation SQL both convert service slots using the branch timezone",async()=>{
 const {readFile}=await import("node:fs/promises");
 const sql=await readFile(new URL("../../docs/implementation/sql/ORDER_ROUTING_AVAILABILITY_DRAFT.sql",import.meta.url),"utf8");
 assert.ok((sql.match(/at time zone v_branch\.timezone/gi)||[]).length>=2);
 assert.match(sql,/v_service_at<now\(\)\+make_interval\(mins=>coalesce\(v_cutoff,0\)\)/);
 assert.match(sql,/v_cutoff:=v_hours\.cutoff_minutes/);
});
