import { mkdir, writeFile, appendFile } from "node:fs/promises";
import { pathToFileURL } from "node:url";
import { readFileSync } from "node:fs";
import { inflateRawSync } from "node:zlib";
import { createHash } from "node:crypto";

const CONTRACT = JSON.parse(readFileSync(new URL("../../docs/acceptance/18-domain-contract.json", import.meta.url), "utf8"));
const LAYERS = CONTRACT.domains[0].required_layers.map(layer => layer.id);
const DOMAINS = CONTRACT.domains.map(domain => [
  domain.id,
  domain.name,
  Object.fromEntries(domain.required_layers.map(layer => [layer.id, layer.job_ids || []])),
]);
const CHECKS = new Map(CONTRACT.domains.map(domain => [
  domain.id,
  Object.fromEntries(domain.required_layers.map(layer => [layer.id, layer.check_ids || []])),
]));

const GATE_ENV = {
  quality_contracts:"QUALITY", mutation_policy:"POLICY", backup_restore_preflight:"BACKUP",
  branch_concurrency_preflight:"BRANCH_CONCURRENCY", public_p0:"PUBLIC_P0",
  browser_smoke:"BROWSER_SMOKE", cors_probes:"CORS", workflow_consolidation:"WORKFLOW",
  tenant_isolation_p01_p15:"TENANT", cross_module_write_boundaries:"CROSS_MODULE",
  migration_reconciliation:"MIGRATION", authenticated_e6:"E6",
};
const clean = (s) => String(s ?? "").replace(/\u001b\[[0-9;]*m/g,"").replace(/(Bearer\s+)[^\s]+/gi,"$1[REDACTED]").replace(/(token|password|secret)(\s*[:=]\s*)[^\s,;]+/gi,"$1$2[REDACTED]").slice(0,500);
export function extractFirstErrorLine(log) {
  const lines = String(log ?? "").split(String.fromCharCode(10));
  const isNoise = line => /node_modules|deprecated|warning/i.test(line)
    || /"test"\s*:\s*"echo.*no test specified/i.test(line)
    || /Error:\s*no test specified/i.test(line);
  const isPassingLine = line => /(?:^|\s)(?:✔|✓|PASS)\s/.test(line);
  const isExplicitFailureLine = line => /^\s*(?:FAIL|BLOCKED)\b/.test(line)
    || /^\d{4}-\d{2}-\d{2}T\S+\s+(?:FAIL|BLOCKED)\b/.test(line)
    || /(?:^|\s)✖\s/.test(line);
  const detail = lines.find(line => !isNoise(line) && !isPassingLine(line) && (
    /(?:AssertionError|TypeError|ReferenceError|SyntaxError|RangeError|FATAL:|ERROR:)/.test(line)
    || isExplicitFailureLine(line)
    || /(?:^|\s)Error:/.test(line)
  ));
  const annotation = lines.find(line => line.includes("##[error]") && !isNoise(line));
  return clean(detail || annotation || "");
}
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
function unzipEntries(bytes) {
  const zip = Buffer.from(bytes);
  const files = [];
  for (let i = 0; i + 46 < zip.length; i++) {
    if (zip.readUInt32LE(i) !== 0x02014b50) continue;
    const method = zip.readUInt16LE(i + 10);
    const compressedSize = zip.readUInt32LE(i + 20);
    const nameLength = zip.readUInt16LE(i + 28);
    const extraLength = zip.readUInt16LE(i + 30);
    const commentLength = zip.readUInt16LE(i + 32);
    const localOffset = zip.readUInt32LE(i + 42);
    const name = zip.subarray(i + 46, i + 46 + nameLength).toString("utf8");
    const localNameLength = zip.readUInt16LE(localOffset + 26);
    const localExtraLength = zip.readUInt16LE(localOffset + 28);
    const dataStart = localOffset + 30 + localNameLength + localExtraLength;
    const compressed = zip.subarray(dataStart, dataStart + compressedSize);
    const content = method === 8 ? inflateRawSync(compressed) : method === 0 ? compressed : Buffer.alloc(0);
    files.push({name,content});
    i += 45 + nameLength + extraLength + commentLength;
  }
  return files;
}
function unzipLogText(bytes) {
  return unzipEntries(bytes).filter(file => file.name.endsWith(".txt")).map(file => file.content.toString("utf8")).join("\n");
}
async function firstError(job, token, apiBase) {
  if (!job || job.conclusion !== "failure") return null;
  if (!job.id) return "Job failed; linked workflow run contains the detailed log.";
  const failedStep = job.steps?.find(step => step.conclusion === "failure")?.name || "unknown step";
  try {
    const response = await fetch(`${apiBase}/actions/jobs/${job.id}/logs`,{headers:{Authorization:`Bearer ${token}`,Accept:"application/vnd.github+json"}});
    if (!response.ok) return `First failing step: ${failedStep}; logs endpoint returned HTTP ${response.status}`;
    const bytes = Buffer.from(await response.arrayBuffer());
    const log = unzipLogText(bytes) || bytes.toString("utf8");
    const line = extractFirstErrorLine(log);
    return line || `First failing step: ${failedStep}; inspect linked job log for the assertion detail.`;
  } catch (error) { return clean(`First failing step: ${failedStep}; ${error.message}`); }
}
export function parseMigrationProvenanceManifest(manifestContent, checksumContent) {
  const source = Buffer.isBuffer(manifestContent) ? manifestContent : Buffer.from(String(manifestContent ?? ""), "utf8");
  const expected = ["20261129170000","20261223160000","20261224120000","20261227162100","20261228120000"];
  const lines = source.toString("utf8").trimEnd().split(/\r?\n/);
  const header = "sequence\tversion\tfilename\tsha256\tgit_blob\tcommit";
  const rows = lines.slice(1).map(line => line.split("\t"));
  const actualChecksum = createHash("sha256").update(source).digest("hex");
  const expectedChecksum = String(checksumContent ?? "").trim().split(/\s+/)[0];
  const rowsValid = rows.length === expected.length && rows.every((row,index) =>
    row.length === 6 && Number(row[0]) === index + 1 && row[1] === expected[index]
    && row[2].startsWith(`${row[1]}_`)
    && /^[a-f0-9]{64}$/i.test(row[3]) && /^[a-f0-9]{40}$/i.test(row[4])
    && /^[a-f0-9]{40}$/i.test(row[5]));
  return {
    status: lines[0] === header && rowsValid && expectedChecksum === actualChecksum ? "PASS" : "FAIL",
    expected_versions: expected,
    count: rows.length,
    checksum: {algorithm:"sha256",expected:expectedChecksum || null,actual:actualChecksum,verified:expectedChecksum === actualChecksum},
    migrations: rows.map(row => ({sequence:Number(row[0]),version:row[1],filename:row[2],sha256:row[3],git_blob:row[4],commit:row[5]})),
    provenance_verified: rowsValid && lines[0] === header,
    order_verified: rowsValid,
  };
}
export function parseUiValidationReport(content) {
  const source = Buffer.isBuffer(content) ? content.toString("utf8") : String(content ?? "");
  // Older browser artifacts ended with the two literal characters "\\n".
  // Accept them for historical evidence while the producer now emits a real newline.
  return JSON.parse(source.replace(/\\n\s*$/, "").trimEnd());
}

function parseJsonlRows(content) {
  return String(content ?? "").split(/\r?\n/).filter(line => line.trim()).map((line,index) => {
    try { return JSON.parse(line); }
    catch (error) { throw new Error("Invalid JSONL evidence at line " + (index + 1) + ": " + error.message); }
  });
}
const probeStatus = row => {
  if (!row || row.executed !== true) return "BLOCKED";
  if (row.status === "PASS") return "PASS";
  if (row.status === "FAIL") return "FAIL";
  if (row.status === "BLOCKED" || row.status === "SKIPPED") return "BLOCKED";
  return "BLOCKED";
};
export function parseTenantIsolationEvidence(content) {
  const rows = parseJsonlRows(content);
  const required = Array.from({length:15},(_,index)=>"P"+String(index+1).padStart(2,"0"));
  const probes = rows.filter(row => /^P[0-9]{2}$/.test(String(row.probeId || "")));
  const byId = new Map(probes.map(row => [row.probeId,row]));
  const missing = required.filter(id => !byId.has(id));
  const unexecuted = required.filter(id => byId.has(id) && byId.get(id).executed !== true);
  const failed = required.filter(id => byId.has(id) && byId.get(id).status === "FAIL");
  const blocked = required.filter(id => byId.has(id) && ["BLOCKED","SKIPPED"].includes(byId.get(id).status));
  const status = failed.length ? "FAIL" : missing.length || unexecuted.length || blocked.length ? "BLOCKED"
    : required.every(id => byId.get(id).status === "PASS") ? "PASS" : "BLOCKED";
  return {status,required:15,executed:required.length-missing.length-unexecuted.length,pass:required.filter(id=>byId.get(id)?.status==="PASS" && byId.get(id)?.executed===true).length,fail:failed.length,blocked:blocked.length+missing.length+unexecuted.length,missing,unexecuted,probes:required.map(id=>({probe_id:id,status:byId.has(id)?probeStatus(byId.get(id)):"NOT_RUN",executed:byId.get(id)?.executed===true}))};
}
export function parseCrossModuleEvidence(content) {
  const rows = parseJsonlRows(content);
  const probes = rows.filter(row => row.probeId && row.probeId !== "FIXTURE");
  const finance = probes.find(row => row.probeId === "FINANCE-OWN-TENANT-READ") || null;
  const counts = {pass:probes.filter(row=>row.status==="PASS" && row.executed===true).length,fail:probes.filter(row=>row.status==="FAIL" && row.executed===true).length,blocked:probes.filter(row=>row.status==="BLOCKED" || row.status==="SKIPPED" || row.executed!==true).length};
  return {status:counts.fail?"FAIL":counts.blocked?"BLOCKED":probes.length && counts.pass===probes.length?"PASS":"NOT_RUN",counts,probe_count:probes.length,finance_own_tenant_read:finance?{probe_id:finance.probeId,status:probeStatus(finance),executed:finance.executed===true,authorization_evaluated:finance.authorizationEvaluated===true,http_status:finance.evidence?.httpStatus ?? null,expected_http_status:finance.evidence?.expectedHttpStatus ?? null,actual_result:finance.actualResult ?? null}:null,probes:probes.map(row=>({probe_id:row.probeId,status:probeStatus(row),executed:row.executed===true,authorization_evaluated:row.authorizationEvaluated===true,http_status:row.evidence?.httpStatus ?? null,actual_result:row.actualResult ?? null}))};
}
 
export function buildAcceptanceSummary(env = process.env, jobs = [], artifacts = [], browserUiReport = null, migrationProvenance = null, tenantIsolationEvidence = null, crossModuleEvidence = null) {
  const aliases = {
    "owner-command-center-runtime":"Owner-only read access and non-owner denial",
    "procurement-contract":"Procurement/Supplier contract gate",
    "internal-table-deny-policy-contract":"Internal table deny-policy contract",
    "mutation-policy":"Staging mutation policy audit",
    "legacy-contract-path-filter":"Filter consolidated domain contract paths",
    "owner-cashier-access-attestation":"Owner-audited Cashier access attestation",
    "qa-finance-controller-provisioning":"Provision dedicated Staging QA Finance Controller",
    "owner-auth-repair":"Repair existing Staging Platform Owner Auth metadata",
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
  const runUrl = env.GITHUB_SERVER_URL && env.GITHUB_REPOSITORY && env.GITHUB_RUN_ID
    ? `${env.GITHUB_SERVER_URL}/${env.GITHUB_REPOSITORY}/actions/runs/${env.GITHUB_RUN_ID}` : null;
  let needsResults = {};
  try { needsResults = JSON.parse(env.JOB_RESULTS || "{}"); } catch {}
  const byName = new Map();
  for (const [jobId, result] of Object.entries(needsResults)) {
    const apiName = aliases[jobId] || jobId;
    const detail = jobs.find(job => job.name === apiName || job.name.toLowerCase() === jobId.replaceAll("-"," ").toLowerCase() || job.name.toLowerCase().includes(jobId.replaceAll("-"," ").toLowerCase()));
    byName.set(jobId, detail ? {...detail, conclusion: result.result || detail.conclusion} : {name:apiName, conclusion:result.result, status:["success","failure","skipped","cancelled"].includes(result.result) ? "completed" : "queued", html_url:runUrl});
  }
  for (const [jobId, apiName] of Object.entries(aliases)) {
    if (byName.has(jobId)) continue;
    const detail = jobs.find(job => job.name === apiName);
    if (detail) byName.set(jobId, detail);
  }
  const artifactLinks = artifacts.map(a => ({name:a.name,url:runUrl ? `${runUrl}/artifacts/${a.id}` : a.archive_download_url || null}));
  const domainRows = DOMAINS.map(([id,name,mapping]) => {
    const layers = Object.fromEntries(LAYERS.map(layer => {
      const ids = mapping[layer] || [];
      const mappedTests = (CONTRACT.test_inventory || []).filter(test => test.domain_ids.includes(id) && test.layer_ids.includes(layer));
      const testEvidence = mappedTests.map(test => {
        const execution = test.execution_job_ids.map(jobId => ({job_id:jobId,github_job_id:byName.get(jobId)?.id || null,status:statusOf(byName.get(jobId)),job:byName.get(jobId)?.name || jobId,url:byName.get(jobId)?.html_url || runUrl}));
        const executionStatus = !execution.length ? "NOT_RUN"
          : execution.some(item => item.status === "FAIL") ? "PARTIAL"
          : execution.some(item => item.status === "BLOCKED") ? "BLOCKED"
          : execution.some(item => item.status === "SKIPPED" || item.status === "NOT_RUN") ? "NOT_RUN"
          : execution.every(item => item.status === "PASS") ? "PASS"
          : execution.some(item => item.status === "IN_PROGRESS") ? "IN_PROGRESS" : "PARTIAL";
        const sourceUrl = env.GITHUB_SERVER_URL && env.GITHUB_REPOSITORY && env.CANDIDATE_SHA
          ? `${env.GITHUB_SERVER_URL}/${env.GITHUB_REPOSITORY}/blob/${env.CANDIDATE_SHA}/${test.path}` : null;
        return {path:test.path,domains:test.domain_ids,layers:test.layer_ids,execution_state:test.execution_state,status:executionStatus,execution,source_url:sourceUrl};
      });
      const wiredTestEvidence = testEvidence.filter(test => test.execution_state === "WIRED");
      const testLayerStatus = wiredTestEvidence.length === 0 ? null
        : wiredTestEvidence.some(test => test.status === "PARTIAL") ? "PARTIAL"
        : wiredTestEvidence.some(test => test.status === "BLOCKED") ? "BLOCKED"
        : wiredTestEvidence.every(test => test.status === "PASS") ? "PASS"
        : wiredTestEvidence.some(test => test.status === "IN_PROGRESS") ? "IN_PROGRESS" : "NOT_RUN";
      const linked = ids.map(jobId => byName.get(jobId)).filter(Boolean);
      const financeProbe = id === "D11" && ["backend_api","security"].includes(layer) ? crossModuleEvidence?.finance_own_tenant_read : null;
      const statuses = ids.map(jobId => jobId === "tenant-isolation"
        ? (tenantIsolationEvidence?.status || "BLOCKED") : statusOf(byName.get(jobId)));
      if (financeProbe) statuses.push(financeProbe.status);
      const mappedCheckNames = CHECKS.get(id)?.[layer] || [];
      const mappedChecks = mappedCheckNames.map(label => browserUiReport?.checks?.find(check => check.label === label)).filter(Boolean);
      const hasMappedCheckEvidence = mappedCheckNames.length > 0 && mappedChecks.length === mappedCheckNames.length;
      const mappedCheckStatus = hasMappedCheckEvidence
        ? mappedChecks.some(check => check.status === "FAIL") ? "FAIL"
          : mappedChecks.some(check => check.status === "BLOCKED") ? "BLOCKED"
          : mappedChecks.every(check => check.status === "PASS") ? "PASS" : "PARTIAL"
        : null;
      // A generic ERP shell check must never be inherited by an unmapped business domain.
      // UI/UX evidence is domain-specific: no check IDs means NOT_RUN, not a shell-derived PASS.
      const uiCheckNames = (layer === "ui" || layer === "ux") ? mappedCheckNames : [];
      const uiChecks = uiCheckNames.map(label => browserUiReport?.checks?.find(check => check.label === label)).filter(Boolean);
      const responsiveStepPresent = (byName.get("browser-smoke")?.steps || []).some(step => step.name === "Run responsive UI/UX assertions (desktop and mobile)");
      const hasUiEvidence = (layer === "ui" || layer === "ux") && responsiveStepPresent && uiCheckNames.length > 0 && uiChecks.length === uiCheckNames.length;
      const captureOnly = (layer === "ui" || layer === "ux") && ids.length > 0 && !hasUiEvidence;
      const baseStatuses = hasMappedCheckEvidence
        ? ids.filter(jobId => jobId !== "browser-smoke").map(jobId => statusOf(byName.get(jobId)))
        : statuses;
      const rawStatus = ids.length
        ? hasMappedCheckEvidence && baseStatuses.length === 0 ? "PASS" : aggregate(baseStatuses)
        : "NOT_RUN";
      const uiStatus = hasUiEvidence
        ? uiChecks.some(check => check.status === "FAIL") ? "FAIL"
          : uiChecks.some(check => check.status === "BLOCKED") ? "BLOCKED"
          : uiChecks.every(check => check.status === "PASS") ? "PASS" : "PARTIAL"
        : null;
      const checkStatus = mappedCheckStatus || uiStatus;
      const baseLayerStatus = hasMappedCheckEvidence
        ? checkStatus === "PASS" ? rawStatus : checkStatus
        : uiStatus || (captureOnly && rawStatus === "PASS" ? "NOT_RUN" : rawStatus);
      const responsiveLayerHasDirectEvidence = (layer === "ui" || layer === "ux") && Boolean(uiStatus);
      const globalQualityOnly = ids.length > 0 && ids.every(jobId => jobId === "quality-contracts");
      const status = responsiveLayerHasDirectEvidence ? baseLayerStatus
        : globalQualityOnly && testLayerStatus === "PASS" ? "PARTIAL"
        : baseLayerStatus === "FAIL" ? "FAIL"
        : baseLayerStatus === "BLOCKED" || testLayerStatus === "BLOCKED" ? "BLOCKED"
        : baseLayerStatus === "PASS" && ["PARTIAL","NOT_RUN"].includes(testLayerStatus) ? "PARTIAL"
        : baseLayerStatus === "PASS" && testLayerStatus === "IN_PROGRESS" ? "IN_PROGRESS"
        : baseLayerStatus === "NOT_RUN" && ["PASS","PARTIAL"].includes(testLayerStatus) ? "PARTIAL"
        : baseLayerStatus === "NOT_RUN" && testLayerStatus === "IN_PROGRESS" ? "IN_PROGRESS"
        : baseLayerStatus;
      const evidence = ids.map(jobId => {
        const job = byName.get(jobId);
        if (!job) return null;
        const subcheckStatus = hasMappedCheckEvidence && jobId === "browser-smoke" ? mappedCheckStatus : null;
        const tenantSubcheckStatus = jobId === "tenant-isolation" ? (tenantIsolationEvidence?.status || "BLOCKED") : null;
        return {
          job:job.name,status:subcheckStatus || uiStatus || tenantSubcheckStatus || statusOf(job),workflow_job_status:statusOf(job),
          checks:hasMappedCheckEvidence ? mappedChecks.map(check => ({label:check.label,status:check.status})) : undefined,
          subcheck:tenantSubcheckStatus ? "P01-P15 tenant-isolation JSONL" : undefined,
          job_id:job.id || null,url:job.html_url || (runUrl && job.id ? `${runUrl}/job/${job.id}` : runUrl)
        };
      }).filter(Boolean);
      if (financeProbe) evidence.push({job:"Cross-module FINANCE-OWN-TENANT-READ",status:financeProbe.status,workflow_job_status:statusOf(byName.get("tenant-isolation")),subcheck:"cross-module-negative-evidence.jsonl",http_status:financeProbe.http_status,authorization_evaluated:financeProbe.authorization_evaluated,url:runUrl});
      const artifactsForLayer = artifactLinks.filter(a => ids.some(jobId => a.name.toLowerCase().includes(jobId)) || (layer === "database" && /migration-history|migration-replay/i.test(a.name)) || ((layer === "ui" || layer === "ux") && /browser-smoke|screenshot/i.test(a.name)) || (layer === "performance" && /150-branch|backup-restore/i.test(a.name)));
      return [layer,{status,jobs:ids,evidence,tests:testEvidence,test_summary:{total:testEvidence.length,wired:wiredTestEvidence.length,not_wired:testEvidence.filter(test => test.execution_state === "NOT_WIRED").length,status:testLayerStatus || "NOT_RUN"},first_error:null,first_issue:(evidence.find(item => item.status !== "PASS") || testEvidence.flatMap(item => item.execution || []).find(item => item.status !== "PASS")) ? `${(evidence.find(item => item.status !== "PASS") || testEvidence.flatMap(item => item.execution || []).find(item => item.status !== "PASS")).status}: ${(evidence.find(item => item.status !== "PASS") || testEvidence.flatMap(item => item.execution || []).find(item => item.status !== "PASS")).job || (evidence.find(item => item.status !== "PASS") || testEvidence.flatMap(item => item.execution || []).find(item => item.status !== "PASS")).path || "mapped test evidence"}` : status !== "PASS" ? `${status}: no directly executed evidence for this layer` : null,artifacts:artifactsForLayer,...(captureOnly ? {capture_only:true,validation_note:"Screenshot capture is retained as visual evidence only; dedicated viewport, overflow, accessibility and interaction assertions are required for UI/UX PASS."} : {})}];
    }));
    const layerStatuses = Object.values(layers).map(x=>x.status);
    const status = aggregate(layerStatuses);
    const firstFailedLayer = Object.entries(layers).find(([,layer]) => layer.status === "FAIL");
    const firstFailed = firstFailedLayer?.[1].evidence.find(x => x.status === "FAIL");
    const firstIssueLayer = Object.entries(layers).find(([,layer]) => layer.status !== "PASS");
    const firstIssueEvidence = firstIssueLayer?.[1].evidence.find(item => item.status !== "PASS");
    const firstIssueDetail = firstIssueLayer ? {
      layer:firstIssueLayer[0],
      status:firstIssueLayer[1].status,
      first_error:firstIssueLayer[1].first_error || null,
      jobs:firstIssueLayer[1].evidence.map(item => ({job:item.job,status:item.status,url:item.url})),
      artifacts:firstIssueLayer[1].artifacts,
      tests:firstIssueLayer[1].tests.map(item => ({path:item.path,status:item.status,execution:item.execution})),
    } : null;
    return {id,name,status,layers,first_error:null,first_issue:firstIssueLayer?.[1].first_issue || null,first_issue_detail:firstIssueDetail,first_issue_layer:firstIssueLayer?.[0] || null,first_issue_status:firstIssueLayer?.[1].status || null,first_issue_job:firstIssueEvidence?.job || null,first_issue_url:firstIssueEvidence?.url || null,first_failure_layer:firstFailedLayer?.[0] || null,first_failure_job:firstFailed?.job || null,first_failure_url:firstFailed?.url || null};
  });
  const domainStatusCounts = Object.fromEntries(["PASS","PARTIAL","FAIL","BLOCKED","IN_PROGRESS","NOT_RUN"].map(status => [status,domainRows.filter(domain => domain.status === status).length]));
  const layerStatusCounts = Object.fromEntries(["PASS","PARTIAL","FAIL","BLOCKED","IN_PROGRESS","NOT_RUN","SKIPPED"].map(status => [status,domainRows.reduce((total,domain) => total + Object.values(domain.layers).filter(layer => layer.status === status).length,0)]));
  const raw = Object.fromEntries(Object.entries(GATE_ENV).map(([k,v])=>[k,env[v]]));
  const gates = Object.fromEntries(Object.entries(raw).map(([name,result])=>[
    name,
    name==="workflow_consolidation" && result==="success" && env.WORKFLOW_COMPLETE!=="true" ? "BLOCKED" :
    name==="migration_reconciliation" && result==="success" && env.MIGRATION_E6_READY!=="true" ? "BLOCKED" :
    name==="backup_restore_preflight" && result==="success" && env.BACKUP_EXECUTED!=="true" ? "BLOCKED" :
    name==="branch_concurrency_preflight" && result==="success" && env.BRANCH_CONCURRENCY_EXECUTED!=="true" ? "BLOCKED" :
    result==="success" ? "PASS" : result==="failure" ? "FAIL" : "BLOCKED"
  ]));
  gates.tenant_isolation_p01_p15 = tenantIsolationEvidence?.status || "BLOCKED";
  gates.cross_module_write_boundaries = crossModuleEvidence?.probe_count ? crossModuleEvidence.status : "BLOCKED";
  const blockedReasons = {};
  for (const [name, result] of Object.entries(raw)) {
    if (gates[name] !== "BLOCKED") continue;
    blockedReasons[name] =
      name === "tenant_isolation_p01_p15" && !tenantIsolationEvidence ? "tenant_isolation_subsuite_artifact_missing" :
      name === "cross_module_write_boundaries" && (!result || result === "skipped") && ["skipped", ""].includes(env.TENANT || "") ? "tenant_isolation_workflow_not_dispatched_on_this_event" :
      name === "cross_module_write_boundaries" && !crossModuleEvidence?.probe_count ? "cross_module_subsuite_artifact_missing" :
      name === "cross_module_write_boundaries" && crossModuleEvidence?.status === "BLOCKED" ? "cross_module_probes_blocked_or_not_authorization_evaluated" :
      name === "tenant_isolation_p01_p15" && tenantIsolationEvidence.status === "BLOCKED" ? "tenant_isolation_subsuite_incomplete_or_unexecuted" :
      name === "cross_module_write_boundaries" && result === "blocked" ? "release_gate_closed_before_mutation_authorization" :
      name === "cross_module_write_boundaries" && (!result || result === "skipped") && ["skipped", ""].includes(env.TENANT || "") ? "tenant_isolation_workflow_not_dispatched_on_this_event" :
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
  const mappedLayerCount = CONTRACT.domains.reduce((n, domain) => n + domain.required_layers.filter(layer => layer.job_ids.length > 0).length, 0);
  const testLayerCells = new Set((CONTRACT.test_inventory || []).flatMap(test => test.domain_ids.flatMap(domainId => test.layer_ids.map(layerId => `${domainId}:${layerId}`))));
  const directLayerCells = new Set(CONTRACT.domains.flatMap(domain => domain.required_layers.filter(layer => layer.job_ids.length).map(layer => `${domain.id}:${layer.id}`)));
  const anyEvidenceCells = new Set([...testLayerCells,...directLayerCells]);
  const testInventorySummary = {
    total: (CONTRACT.test_inventory || []).length,
    wired: (CONTRACT.test_inventory || []).filter(test => test.execution_state === "WIRED").length,
    not_wired: (CONTRACT.test_inventory || []).filter(test => test.execution_state === "NOT_WIRED").length,
    domain_layer_cells: testLayerCells.size,
    domain_layer_cells_with_any_evidence:anyEvidenceCells.size,
    domain_layer_cells_without_any_evidence:18*8-anyEvidenceCells.size,
    test_only_cells:[...testLayerCells].filter(cell => !directLayerCells.has(cell)).length,
    job_only_cells:[...directLayerCells].filter(cell => !testLayerCells.has(cell)).length,
    tests: (CONTRACT.test_inventory || []).map(test => ({
      path:test.path,domains:test.domain_ids,layers:test.layer_ids,execution_job_ids:test.execution_job_ids,
      execution_state:test.execution_state,
      source_url:env.GITHUB_SERVER_URL && env.GITHUB_REPOSITORY && env.CANDIDATE_SHA ? `${env.GITHUB_SERVER_URL}/${env.GITHUB_REPOSITORY}/blob/${env.CANDIDATE_SHA}/${test.path}` : null,
    })),
  };
  const browserArtifacts = artifactLinks.filter(a => /browser-smoke|screenshot/i.test(a.name));
  const browserJob = byName.get("browser-smoke");
  const uiRequired = ["BROWSER-DESKTOP-ERP-LOAD","BROWSER-MOBILE-ERP-LOAD","BROWSER-MOBILE-KITCHEN-WORKSPACE","BROWSER-MOBILE-INVENTORY-WORKSPACE","BROWSER-DESKTOP-CASHIER-WORKSPACE","BROWSER-DESKTOP-KITCHEN-WORKSPACE","BROWSER-DESKTOP-INVENTORY-WORKSPACE","BROWSER-DESKTOP-PROCUREMENT-WORKSPACE","BROWSER-MOBILE-PROCUREMENT-WORKSPACE","BROWSER-MOBILE-HOMEPAGE"];
  const uiChecksComplete = uiRequired.every(label => browserUiReport?.checks?.some(check => check.label === label));
  const browserValidated = uiChecksComplete && uiRequired.every(label => browserUiReport.checks.find(check => check.label === label)?.status === "PASS");
  const visualCapture = { status: !browserArtifacts.length ? "NOT_CAPTURED" : browserValidated ? "CAPTURED_AND_VALIDATED" : "CAPTURED_NOT_VISUALLY_VALIDATED", artifacts: browserArtifacts, checks: browserUiReport?.checks || [], validation_note: browserValidated ? "Desktop/mobile viewport, overflow, accessibility and interaction assertions passed; security/API probes are reported separately from UI/UX." : "Screenshot capture proves rendering occurred; UI/UX PASS requires separate viewport, overflow, accessibility and interaction assertions." };
  const learningGuideUrl = env.GITHUB_SERVER_URL && env.GITHUB_REPOSITORY && env.CANDIDATE_SHA ? `${env.GITHUB_SERVER_URL}/${env.GITHUB_REPOSITORY}/blob/${env.CANDIDATE_SHA}/docs/acceptance/18-domain-acceptance.md` : null;
  return {
    schema_version:3, product:"D’Lice Business System Acceptance & Learning Dashboard",
    candidate_sha:env.CANDIDATE_SHA || null, run_id:env.GITHUB_RUN_ID || null,
    run_url:runUrl, status:hasFailure?"FAIL":allPass?"PASS":"BLOCKED",
    gates, blocked_reasons:blockedReasons, confirmations:{read_only_migration_reconciliation:env.CONFIRM_READ_ONLY==="true",staging_mutations:env.CONFIRM_MUTATIONS==="true"},
    domain_count:18, layer_count:8, workflow_job_count:CONTRACT.workflow_job_inventory.length, status_counts:{domains:domainStatusCounts,layers:layerStatusCounts}, coverage:{workflow_jobs_mapped:CONTRACT.workflow_job_inventory.length,domain_layers_mapped:mappedLayerCount,domain_layers_unmapped:18*8-mappedLayerCount,test_inventory_total:testInventorySummary.total,test_inventory_wired:testInventorySummary.wired,test_inventory_not_wired:testInventorySummary.not_wired,test_inventory_domain_layer_cells:testInventorySummary.domain_layer_cells,domain_layers_with_any_evidence:testInventorySummary.domain_layer_cells_with_any_evidence,domain_layers_without_any_evidence:testInventorySummary.domain_layer_cells_without_any_evidence,test_only_domain_layers:testInventorySummary.test_only_cells,job_only_domain_layers:testInventorySummary.job_only_cells}, learning_guide_url:learningGuideUrl, visual_capture:visualCapture, test_inventory:testInventorySummary, domains:domainRows,
    artifacts:artifactLinks, tenant_isolation_evidence:tenantIsolationEvidence || {status:"NOT_RUN",required:15,executed:0,pass:0,fail:0,blocked:15}, cross_module_evidence:crossModuleEvidence || {status:"NOT_RUN",probe_count:0,counts:{pass:0,fail:0,blocked:0},finance_own_tenant_read:null}, migration_provenance:migrationProvenance || {status:"NOT_RUN",count:0,provenance_verified:false,order_verified:false,checksum:{verified:false}}, release_gates_opened:false, business_payloads_sent_by_orchestrator:false,
  };
}
async function main() {
  const env=process.env, token=env.GITHUB_TOKEN, apiBase=`https://api.github.com/repos/${env.GITHUB_REPOSITORY}`;
  let jobs=[], artifacts=[], browserUiReport=null, migrationProvenance=null, tenantIsolationEvidence=null, crossModuleEvidence=null;
  if (token && env.GITHUB_RUN_ID) {
    try {
      const [j,a]=await Promise.all([apiJson(`${apiBase}/actions/runs/${env.GITHUB_RUN_ID}/jobs?per_page=100`,token),apiJson(`${apiBase}/actions/runs/${env.GITHUB_RUN_ID}/artifacts?per_page=100`,token)]);
      jobs=j.jobs||[]; artifacts=a.artifacts||[];
      const browserArtifact=artifacts.find(item => /browser-smoke-results/i.test(item.name));
      if (browserArtifact) {
        try {
          const response=await fetch(`${apiBase}/actions/artifacts/${browserArtifact.id}/zip`,{headers:{Authorization:`Bearer ${token}`,Accept:"application/vnd.github+json"}});
          if (!response.ok) throw new Error(`artifact download returned HTTP ${response.status}`);
          const entries=unzipEntries(Buffer.from(await response.arrayBuffer()));
          const uiFile=entries.find(file => file.name.endsWith("ui-ux-validation.json"));
          if (uiFile) browserUiReport=parseUiValidationReport(uiFile.content);
        } catch(error) { console.error("Browser UI/UX evidence lookup warning:",clean(error.message)); }
      }
      const tenantArtifact=artifacts.find(item => /staging-tenant-isolation-evidence/i.test(item.name));
      if (tenantArtifact) {
        try {
          const response=await fetch(`${apiBase}/actions/artifacts/${tenantArtifact.id}/zip`,{headers:{Authorization:`Bearer ${token}`,Accept:"application/vnd.github+json"}});
          if (!response.ok) throw new Error(`artifact download returned HTTP ${response.status}`);
          const entries=unzipEntries(Buffer.from(await response.arrayBuffer()));
          const tenantFile=entries.find(file => file.name.endsWith("staging-tenant-isolation-evidence.jsonl"));
          const crossFile=entries.find(file => file.name.endsWith("cross-module-negative-evidence.jsonl"));
          if (tenantFile) tenantIsolationEvidence=parseTenantIsolationEvidence(tenantFile.content);
          if (crossFile) crossModuleEvidence=parseCrossModuleEvidence(crossFile.content);
        } catch(error) { console.error("Tenant/cross-module subcheck evidence lookup warning:",clean(error.message)); }
      }
      const migrationArtifact=artifacts.find(item => /staging-migration-history-reconciliation/i.test(item.name));
      if (migrationArtifact) {
        try {
          const response=await fetch(`${apiBase}/actions/artifacts/${migrationArtifact.id}/zip`,{headers:{Authorization:`Bearer ${token}`,Accept:"application/vnd.github+json"}});
          if (!response.ok) throw new Error(`artifact download returned HTTP ${response.status}`);
          const entries=unzipEntries(Buffer.from(await response.arrayBuffer()));
          const manifest=entries.find(file => file.name.endsWith("staging-migration-provenance.tsv"));
          const checksum=entries.find(file => file.name.endsWith("staging-migration-provenance.tsv.sha256"));
          if (manifest && checksum) migrationProvenance=parseMigrationProvenanceManifest(manifest.content,checksum.content);
        } catch(error) { console.error("Migration provenance evidence lookup warning:",clean(error.message)); }
      }
    } catch(error) { console.error("Evidence API lookup warning:",clean(error.message)); }
  }
  const report=buildAcceptanceSummary(env,jobs,artifacts,browserUiReport,migrationProvenance,tenantIsolationEvidence,crossModuleEvidence);
  if (token) {
    for (const domain of report.domains) {
      for (const layer of Object.values(domain.layers)) {
        const failed = layer.evidence.find(item => item.status === "FAIL");
        const failedTestExecution = layer.tests.flatMap(test => test.execution || []).find(item => item.status === "FAIL");
        if (failed) {
          const job = jobs.find(item => item.id === failed.job_id);
          layer.first_error = await firstError(job,token,apiBase);
        } else if (failedTestExecution?.github_job_id) {
          const job = jobs.find(item => item.id === failedTestExecution.github_job_id);
          const detail = await firstError(job,token,apiBase);
          layer.first_error = `Global quality-suite failure (file-level attribution not isolated): ${detail}`;
          layer.first_error_scope = "global_quality_suite";
        }
        if (!layer.first_error) {
          const firstNonPass = layer.evidence.find(item => item.status !== "PASS")
            || layer.tests.flatMap(item => item.execution || []).find(item => item.status !== "PASS");
          layer.first_issue = firstNonPass
            ? `${firstNonPass.status}: ${firstNonPass.job || firstNonPass.path || "mapped test evidence"}`
            : layer.status !== "PASS" ? `${layer.status}: no directly executed evidence for this layer` : null;
        }
      }
      domain.first_error = Object.values(domain.layers).map(layer => layer.first_error).find(Boolean) || null;
      const firstIssueLayer = Object.entries(domain.layers).find(([,layer]) => layer.status !== "PASS");
      const firstIssueEvidence = firstIssueLayer?.[1].evidence.find(item => item.status !== "PASS");
      domain.first_issue = firstIssueLayer?.[1].first_issue || null;
      domain.first_issue_layer = firstIssueLayer?.[0] || null;
      domain.first_issue_status = firstIssueLayer?.[1].status || null;
      domain.first_issue_job = firstIssueEvidence?.job || null;
      domain.first_issue_url = firstIssueEvidence?.url || null;
    }
  }
  await mkdir("artifacts",{recursive:true});
  await writeFile("artifacts/master-acceptance-summary.json",JSON.stringify(report,null,2)+"\n");
  const layerCell = layer => {
    const jobLinks = layer.evidence.map(item => `[${item.job}](${item.url}) · ${item.status}`);
    const testLinks = (layer.tests || []).slice(0,2).filter(test => test.source_url).map(test => `[test: ${test.path.split("/").pop()}](${test.source_url}) · ${test.status}`);
    const testSummary = layer.test_summary?.total ? `tests: ${layer.test_summary.wired}/${layer.test_summary.total} wired; ${layer.test_summary.not_wired} unwired` : "";
    const artifactLinks = layer.artifacts.map(item => `[artifact: ${item.name}](${item.url})`);
    const error = layer.first_error ? `error: ${clean(layer.first_error).replaceAll("|","\\|")}` : layer.first_issue ? `first issue: ${clean(layer.first_issue).replaceAll("|","\\|")}` : "";
    return [`**${layer.status}**`, ...jobLinks, testSummary, ...testLinks, error, ...artifactLinks].filter(Boolean).join("<br>") || "NOT_RUN";
  };
  const rows=report.domains.map(d=>`| ${d.id} | ${d.name} | ${d.status} | ${LAYERS.map(layer => layerCell(d.layers[layer])).join(" | ")} | ${d.first_failure_job ? `[${d.first_failure_job}](${d.first_failure_url})` : "—"} | ${clean(d.first_error||d.first_issue||"—").replaceAll("|","\\|")} |`).join("\n");
  const md=`## D’Lice Business System Acceptance & Learning Dashboard\n\n- Candidate SHA: ${report.candidate_sha||"unknown"}\n- Overall: **${report.status}**\n- Domain coverage: 18 domains × 8 layers\n- Domain statuses: ${Object.entries(report.status_counts.domains).map(([status,count])=>`${status} ${count}`).join(" · ")}.\n- Layer statuses: ${Object.entries(report.status_counts.layers).map(([status,count])=>`${status} ${count}`).join(" · ")}.\n- Workflow jobs mapped: ${report.coverage.workflow_jobs_mapped}/${report.workflow_job_count}; direct domain-layer evidence: ${report.coverage.domain_layers_mapped}/144; unmapped layers: ${report.coverage.domain_layers_unmapped}.\n- Test inventory: ${report.coverage.test_inventory_wired}/${report.coverage.test_inventory_total} wired; ${report.coverage.test_inventory_not_wired} unwired; test-file mappings cover ${report.coverage.test_inventory_domain_layer_cells} cells. Combined direct-job and test evidence covers ${report.coverage.domain_layers_with_any_evidence}/144 cells; ${report.coverage.domain_layers_without_any_evidence} have neither.\n- Business process maps and domain learning guide: ${report.learning_guide_url ? `[Open the 18-domain process maps](${report.learning_guide_url})` : "not available for this run"}.\n- Evidence is job-linked; skipped and unrun tests are never PASS.\n- Visual capture: **${report.visual_capture.status}**; individual UI/UX assertions and screenshot artifacts are linked in the corresponding domain/layer cells.\n- Migration provenance: **${report.migration_provenance.status}**; ${report.migration_provenance.count}/5 ordered migrations; SHA-256 verified: ${report.migration_provenance.checksum.verified ? "yes" : "no"}; Git provenance verified: ${report.migration_provenance.provenance_verified ? "yes" : "no"}.\n\n| ID | Domain | Status | Database | Business Process | Backend/API | Integrations | Security | UI | UX | Performance | First failing job | First error |\n|---|---|---|---|---|---|---|---|---|---|---|---|---|\n${rows}\n\n### Hosted migration provenance\n\n| Sequence | Migration | SHA-256 | Git blob | Provenance commit |\n|---:|---|---|---|---|\n${report.migration_provenance.migrations?.map(m => `| ${m.sequence} | ${m.filename} | ` + "`" + `${m.sha256}` + "`" + ` | ` + "`" + `${m.git_blob}` + "`" + ` | ` + "`" + `${m.commit}` + "`" + ` |`).join("\n") || "| — | Manifest unavailable | — | — | — |"}\n\n### First failure\n\n${report.domains.find(d=>d.first_error)?.first_error || "No failure annotation extracted; inspect linked job logs."}\n\n### Evidence artifacts\n\n${report.artifacts.map(a=>`- [${a.name}](${a.url})`).join("\n")||"- No artifacts published."}\n`;
  if (env.GITHUB_STEP_SUMMARY) await appendFile(env.GITHUB_STEP_SUMMARY,md);
  console.log(JSON.stringify(report,null,2));
  if (report.status==="FAIL") process.exitCode=1;
}
if (process.argv[1] && import.meta.url===pathToFileURL(process.argv[1]).href) await main();
