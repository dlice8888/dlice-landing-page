import { mkdir, writeFile, appendFile } from "node:fs/promises";
import { pathToFileURL } from "node:url";

const LAYERS = ["database","business_process","backend_api","integrations","security","ui","ux","performance"];
const DOMAINS = [
  ["D01","Executive Command Center",{business_process:["owner-command-center-contract"],backend_api:["owner-command-center-contract","owner-command-center-runtime"],security:["owner-command-center-runtime"],database:["disposable-migration-replay"]}],
  ["D02","POS & Checkout",{database:["disposable-migration-replay","cashier-pos-e6"],business_process:["cashier-pos-e6","resolver-boundaries"],backend_api:["cashier-pos-e6","resolver-boundaries"],integrations:["midtrans-provider-contracts"],security:["cashier-access-verification","tenant-isolation"],ui:["browser-smoke"],ux:["browser-smoke"],performance:["branch-concurrency"]}],
  ["D03","Order Management",{database:["disposable-migration-replay","crm-disposable-replay"],business_process:["authenticated-reseller-order","cookies-reseller-order","authenticated-reseller-e6"],backend_api:["authenticated-reseller-order","resolver-boundaries"],integrations:["midtrans-provider-contracts"],security:["tenant-isolation"],ui:["browser-smoke"],ux:["browser-smoke"],performance:["branch-concurrency"]}],
  ["D04","Kitchen & Production",{database:["disposable-migration-replay","branch-operations-disposable-replay"],business_process:["kitchen-kds-offline-contract","cashier-pos-e6"],backend_api:["kitchen-kds-offline-contract"],security:["tenant-isolation"],ui:["browser-smoke"],ux:["browser-smoke"],performance:["branch-concurrency"]}],
  ["D05","Menu & Recipe",{database:["disposable-migration-replay","crm-disposable-replay"],business_process:["feature-evidence-acceptance"],backend_api:["feature-evidence-acceptance"],security:["tenant-isolation"],ui:["browser-smoke"],ux:["browser-smoke"]}],
  ["D06","Inventory & Warehouse",{database:["disposable-migration-replay","stock-transfer-tenant-boundary"],business_process:["stock-transfer-tenant-boundary","branch-operations-disposable-replay"],backend_api:["stock-transfer-tenant-boundary"],security:["stock-transfer-tenant-boundary","tenant-isolation"],performance:["branch-concurrency"]}],
  ["D07","Procurement & Supplier",{database:["disposable-migration-replay","procurement-receiving-contract"],business_process:["procurement-requisition-contract","procurement-receiving-contract","procurement-positive-e2e"],backend_api:["procurement-requisition-contract","procurement-receiving-contract"],integrations:["feature-evidence-acceptance"],security:["tenant-isolation","procurement-positive-e2e"]}],
  ["D08","Branch Operations",{database:["branch-operations-disposable-replay","disposable-migration-replay"],business_process:["branch-operations-disposable-replay","cashier-pos-e6"],backend_api:["branch-operations-disposable-replay"],security:["tenant-isolation"],ui:["browser-smoke"],ux:["browser-smoke"],performance:["branch-concurrency"]}],
  ["D09","Delivery & Fulfillment",{database:["disposable-migration-replay"],business_process:["authenticated-reseller-e6","authenticated-reseller-order"],backend_api:["authenticated-reseller-e6"],integrations:["midtrans-provider-contracts"],security:["tenant-isolation"],ui:["browser-smoke"],ux:["browser-smoke"]}],
  ["D10","CRM & Loyalty",{database:["crm-disposable-replay"],business_process:["crm-disposable-replay"],backend_api:["crm-disposable-replay"],security:["tenant-isolation"],performance:["branch-concurrency"]}],
  ["D11","Finance & Accounting",{database:["disposable-migration-replay","cashier-pos-e6"],business_process:["cashier-pos-e6","authenticated-reseller-e6"],backend_api:["cashier-pos-e6"],integrations:["midtrans-provider-contracts"],security:["qa-finance-controller-provisioning"],performance:["branch-concurrency"]}],
  ["D12","HR & Workforce",{database:["crm-disposable-replay"],business_process:["qa-finance-controller-provisioning","staging-it-identity-provisioning"],backend_api:["staging-it-identity-provisioning"],security:["tenant-isolation","cashier-access-verification"]}],
  ["D13","Franchise & Expansion",{database:["disposable-migration-replay"],business_process:["feature-evidence-acceptance"],backend_api:["feature-evidence-acceptance"],security:["tenant-isolation"],performance:["branch-concurrency"]}],
  ["D14","BI & Analytics",{database:["crm-disposable-replay"],business_process:["feature-evidence-acceptance"],backend_api:["feature-evidence-acceptance"],security:["tenant-isolation"],performance:["branch-concurrency"]}],
  ["D15","Admin & Access Control",{database:["disposable-migration-replay"],business_process:["cashier-access-verification","owner-cashier-access-attestation"],backend_api:["rest-deny","owner-command-center-runtime"],security:["rest-deny","owner-command-center-runtime","tenant-isolation"]}],
  ["D16","SaaS Tenant Management",{database:["disposable-migration-replay"],business_process:["tenant-isolation"],backend_api:["tenant-isolation"],security:["tenant-isolation","rest-deny"],performance:["branch-concurrency"]}],
  ["D17","Integrations & Automation",{database:["disposable-migration-replay"],business_process:["midtrans-provider-contracts"],backend_api:["midtrans-provider-contracts"],integrations:["midtrans-provider-contracts","feature-evidence-acceptance"],security:["mutation-policy","rest-deny"]}],
  ["D18","Quality / Compliance / Security",{database:["disposable-migration-replay","backup-restore"],business_process:["workflow-consolidation"],backend_api:["public-p0","cors-probes"],integrations:["midtrans-provider-contracts"],security:["mutation-policy","tenant-isolation","rest-deny"],ui:["browser-smoke"],ux:["browser-smoke"],performance:["branch-concurrency","backup-restore"]}],
];

const GATE_ENV = {
  quality_contracts:"QUALITY", mutation_policy:"POLICY", backup_restore_preflight:"BACKUP",
  branch_concurrency_preflight:"BRANCH_CONCURRENCY", public_p0:"PUBLIC_P0",
  browser_smoke:"BROWSER_SMOKE", cors_probes:"CORS", workflow_consolidation:"WORKFLOW",
  tenant_isolation_p01_p15:"TENANT", cross_module_write_boundaries:"CROSS_MODULE",
  migration_reconciliation:"MIGRATION", authenticated_e6:"E6",
};
const clean = (s) => String(s ?? "").replace(/\u001b\[[0-9;]*m/g,"").replace(/(Bearer\s+)[^\s]+/gi,"$1[REDACTED]").replace(/(token|password|secret)(\s*[:=]\s*)[^\s,;]+/gi,"$1$2[REDACTED]").slice(0,500);
function statusOf(job) {
  if (!job) return "NOT_RUN";
  if (job.conclusion === "success") return "PASS";
  if (job.conclusion === "failure" || job.conclusion === "timed_out") return "FAIL";
  if (job.conclusion === "skipped") return "SKIPPED";
  if (job.conclusion === "cancelled" || job.conclusion === "action_required" || job.conclusion === "neutral") return "BLOCKED";
  if (job.status === "in_progress" || job.status === "queued") return "IN_PROGRESS";
  return "NOT_RUN";
}
function aggregate(statuses) {
  if (statuses.includes("FAIL")) return "FAIL";
  if (statuses.includes("BLOCKED")) return "BLOCKED";
  if (statuses.includes("IN_PROGRESS")) return "IN_PROGRESS";
  if (statuses.length && statuses.every(x => x === "PASS")) return "PASS";
  if (statuses.every(x => x === "NOT_RUN")) return "NOT_RUN";
  return "PARTIAL";
}
async function apiJson(url, token) {
  const response = await fetch(url,{headers:{Authorization:`Bearer ${token}`,Accept:"application/vnd.github+json","X-GitHub-Api-Version":"2022-11-28"}});
  if (!response.ok) throw new Error(`GitHub API ${response.status} for ${url}`);
  return response.json();
}
async function firstError(job, token, apiBase) {
  if (!job || job.conclusion !== "failure") return null;
  if (!job.id) return "Job failed; linked workflow run contains the detailed log.";
  try {
    const response = await fetch(`${apiBase}/actions/jobs/${job.id}/logs`,{headers:{Authorization:`Bearer ${token}`,Accept:"application/vnd.github+json"}});
    if (!response.ok) return `Job failed; logs endpoint returned HTTP ${response.status}`;
    const log = await response.text();
    const lines = log.split(/\r?\n/);
    const line = lines.find(x => /##\[error\]|\b(error|failed|assertionerror|exception)\b/i.test(x) && !/node_modules|deprecated|warning/i.test(x));
    return clean(line || "Job failed; inspect linked job log.");
  } catch (error) { return clean(error.message); }
}
export function buildAcceptanceSummary(env = process.env, jobs = [], artifacts = []) {
  const aliases = {
    "owner-command-center-runtime":"Owner-only read access and non-owner denial",
    "stock-transfer-tenant-boundary":"Stock transfer same-tenant boundary regression",
    "branch-operations-disposable-replay":"Branch Operations disposable migration replay",
    "crm-disposable-replay":"CRM disposable database replay and security",
    "disposable-migration-replay":"Full disposable local Supabase migration replay",
    "backup-restore":"Run PostgreSQL 17 dump/restore rehearsal",
    "branch-concurrency":"Run 150-branch tenant-scoped concurrent reads",
    "quality-contracts":"static-checks",
    "public-p0":"Staging public P0 HTTP checks",
    "browser-smoke":"Staging browser smoke",
    "cors-probes":"Staging runtime CORS probes",
    "tenant-isolation":"Run read-only role-based P01-P15",
    "migration-reconciliation":"Verify canonical Staging migration source and remote history",
    "acceptance-summary":"Consolidated acceptance status",
  };
  let needsResults = {};
  try { needsResults = JSON.parse(env.JOB_RESULTS || "{}"); } catch {}
  const byName = new Map();
  for (const [jobId, result] of Object.entries(needsResults)) {
    const apiName = aliases[jobId] || jobId;
    const detail = jobs.find(job => job.name === apiName || job.name.toLowerCase() === jobId.replaceAll("-"," ").toLowerCase() || job.name.toLowerCase().includes(jobId.replaceAll("-"," ").toLowerCase()));
    byName.set(jobId, detail ? {...detail, conclusion: result.result || detail.conclusion} : {name:apiName, conclusion:result.result, status:["success","failure","skipped","cancelled"].includes(result.result) ? "completed" : "queued", html_url:runUrl});
  }
  const runUrl = env.GITHUB_SERVER_URL && env.GITHUB_REPOSITORY && env.GITHUB_RUN_ID
    ? `${env.GITHUB_SERVER_URL}/${env.GITHUB_REPOSITORY}/actions/runs/${env.GITHUB_RUN_ID}` : null;
  const artifactLinks = artifacts.map(a => ({name:a.name,url:runUrl ? `${runUrl}/artifacts/${a.id}` : a.archive_download_url || null}));
  const domainRows = DOMAINS.map(([id,name,mapping]) => {
    const layers = Object.fromEntries(LAYERS.map(layer => {
      const ids = mapping[layer] || [];
      const linked = ids.map(jobId => byName.get(jobId)).filter(Boolean);
      const statuses = ids.map(jobId => statusOf(byName.get(jobId)));
      const status = ids.length ? aggregate(statuses) : "NOT_RUN";
      const evidence = linked.map(job => ({job:job.name,status:statusOf(job),job_id:job.id || null,url:job.html_url || (runUrl && job.id ? `${runUrl}/job/${job.id}` : runUrl)}));
      const artifactsForLayer = artifactLinks.filter(a => ids.some(jobId => a.name.toLowerCase().includes(jobId.replaceAll("-","-")) || (jobId==="browser-smoke" && /browser|screenshot/i.test(a.name))));
      return [layer,{status,jobs:ids,evidence,artifacts:artifactsForLayer}];
    }));
    const layerStatuses = Object.values(layers).map(x=>x.status);
    const status = aggregate(layerStatuses);
    const firstFailed = Object.values(layers).flatMap(x=>x.evidence).find(x=>x.status==="FAIL");
    return {id,name,status,layers,first_error:null,first_failure_job:firstFailed?.job || null};
  });
  const raw = Object.fromEntries(Object.entries(GATE_ENV).map(([k,v])=>[k,env[v]]));
  const gates = Object.fromEntries(Object.entries(raw).map(([name,result])=>[
    name,
    name==="workflow_consolidation" && result==="success" && env.WORKFLOW_COMPLETE!=="true" ? "BLOCKED" :
    name==="migration_reconciliation" && result==="success" && env.MIGRATION_E6_READY!=="true" ? "BLOCKED" :
    name==="backup_restore_preflight" && result==="success" && env.BACKUP_EXECUTED!=="true" ? "BLOCKED" :
    name==="branch_concurrency_preflight" && result==="success" && env.BRANCH_CONCURRENCY_EXECUTED!=="true" ? "BLOCKED" :
    result==="success" ? "PASS" : result==="failure" ? "FAIL" : "BLOCKED"
  ]));
  const blockedReasons = {};
  for (const [name, result] of Object.entries(raw)) {
    if (gates[name] !== "BLOCKED") continue;
    blockedReasons[name] =
      name === "cross_module_write_boundaries" && result === "blocked" ? "release_gate_closed_before_mutation_authorization" :
      name === "backup_restore_preflight" && result === "success" && env.BACKUP_EXECUTED !== "true" ? "backup_restore_step_not_executed" :
      name === "branch_concurrency_preflight" && result === "success" && env.BRANCH_CONCURRENCY_EXECUTED !== "true" ? "branch_concurrency_step_not_executed" :
      name === "workflow_consolidation" && result === "success" && env.WORKFLOW_COMPLETE === "false" ? "workflow_inventory_not_yet_consolidated" :
      name === "workflow_consolidation" && result === "success" ? "workflow_inventory_completion_not_proven" :
      name === "migration_reconciliation" && result === "success" && env.MIGRATION_E6_READY === "false" ? "hosted_migrations_pending_operator_approval" :
      name === "migration_reconciliation" && result === "success" ? "migration_readiness_not_proven" :
      name === "authenticated_e6" && env.CONFIRM_MUTATIONS !== "true" ? "mutation_confirmation_not_provided" :
      result === "cancelled" ? "job_cancelled_before_acceptance" :
      result === "skipped" ? "required_gate_not_executed" : "job_result_missing_or_unrecognized";
  }
  const hasFailure = Object.values(gates).includes("FAIL") || domainRows.some(d=>d.status==="FAIL");
  const allPass = Object.values(gates).every(x=>x==="PASS") && domainRows.every(d=>d.status==="PASS");
  return {
    schema_version:3, product:"D’Lice Business System Acceptance & Learning Dashboard",
    candidate_sha:env.CANDIDATE_SHA || null, run_id:env.GITHUB_RUN_ID || null,
    run_url:runUrl, status:hasFailure?"FAIL":allPass?"PASS":"BLOCKED",
    gates, blocked_reasons:blockedReasons, confirmations:{read_only_migration_reconciliation:env.CONFIRM_READ_ONLY==="true",staging_mutations:env.CONFIRM_MUTATIONS==="true"},
    domain_count:18, layer_count:8, domains:domainRows,
    artifacts:artifactLinks, release_gates_opened:false, business_payloads_sent_by_orchestrator:false,
  };
}
async function main() {
  const env=process.env, token=env.GITHUB_TOKEN, apiBase=`https://api.github.com/repos/${env.GITHUB_REPOSITORY}`;
  let jobs=[], artifacts=[];
  if (token && env.GITHUB_RUN_ID) {
    try { const [j,a]=await Promise.all([apiJson(`${apiBase}/actions/runs/${env.GITHUB_RUN_ID}/jobs?per_page=100`,token),apiJson(`${apiBase}/actions/runs/${env.GITHUB_RUN_ID}/artifacts?per_page=100`,token)]); jobs=j.jobs||[]; artifacts=a.artifacts||[]; }
    catch(error) { console.error("Evidence API lookup warning:",clean(error.message)); }
  }
  const report=buildAcceptanceSummary(env,jobs,artifacts);
  if (token) {
    for (const domain of report.domains) {
      const failed=Object.values(domain.layers).flatMap(x=>x.evidence).find(x=>x.status==="FAIL");
      if (failed) { const job=jobs.find(x=>x.id===failed.job_id); domain.first_error=await firstError(job,token,apiBase); }
    }
  }
  await mkdir("artifacts",{recursive:true});
  await writeFile("artifacts/master-acceptance-summary.json",JSON.stringify(report,null,2)+"\n");
  const rows=report.domains.map(d=>`| ${d.id} | ${d.name} | ${d.status} | ${LAYERS.map(l=>d.layers[l].status).join(" / ")} | ${d.first_failure_job||"—"} |`).join("\n");
  const md=`## D’Lice Business System Acceptance & Learning Dashboard\n\n- Candidate SHA: ${report.candidate_sha||"unknown"}\n- Overall: **${report.status}**\n- Domain coverage: 18 domains × 8 layers\n- Evidence is job-linked; skipped and unrun tests are never PASS.\n\n| ID | Domain | Status | DB / Process / API / Integration / Security / UI / UX / Performance | First failing job |\n|---|---|---|---|---|\n${rows}\n\n### First failure\n\n${report.domains.find(d=>d.first_error)?.first_error || "No failure annotation extracted; inspect linked job logs."}\n\n### Evidence artifacts\n\n${artifactLinks.map(a=>`- [${a.name}](${a.url})`).join("\n")||"- No artifacts published."}\n`;
  if (env.GITHUB_STEP_SUMMARY) await appendFile(env.GITHUB_STEP_SUMMARY,md);
  console.log(JSON.stringify(report,null,2));
  if (report.status==="FAIL") process.exitCode=1;
}
if (process.argv[1] && import.meta.url===pathToFileURL(process.argv[1]).href) await main();
