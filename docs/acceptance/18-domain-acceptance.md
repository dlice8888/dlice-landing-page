# D'Lice Master Staging Acceptance — 18 Domain View

## Tujuan dan aturan pembacaan

Satu workflow tetap menjadi orchestrator. Hasil acceptance dikelompokkan menjadi **18 domain bisnis**, bukan 18 workflow terpisah. Setiap domain memiliki delapan lapisan uji: Database, Business Process, Backend/API, Integrations, Security, UI, UX, dan Performance.

Status domain hanya boleh **PASS** bila seluruh lapisan wajib telah dieksekusi, memiliki bukti, dan lulus. `BLOCKED`, `SKIPPED`, atau `NOT_RUN` tidak boleh ditampilkan sebagai PASS. `PARTIAL` berarti sebagian lapisan telah diuji; `FAIL` berarti ada assertion yang gagal. `NOT_APPLICABLE` tidak menjadi status domain dan wajib disertai alasan eksplisit untuk lapisan terkait.

## 18 domain dan alur bisnis acuan

| ID | Domain | Fokus pengujian | Alur bisnis acuan |
|---|---|---|---|
| D01 | Executive Command Center | KPI, alert, approval queue, drill-down, freshness | Owner → KPI aggregation → alert/exception → drill-down → authorized action → audit event |
| D02 | POS & Checkout | catalog, cart, price snapshot, tax/discount, payment, receipt | Buyer → catalog → cart → server price resolver → order → payment → receipt |
| D03 | Order Management | order lifecycle, idempotency, cancellation, refund, status history | Channel → order validation → acceptance → fulfillment → completion/cancellation → ledger |
| D04 | Kitchen & Production | KDS, ticket routing, recipe consumption, production output | Paid/accepted order → production ticket → preparation → QC → finished goods → fulfillment |
| D05 | Menu & Recipe | menu publication, recipe version, BOM, yield, costing | Approved ingredient → recipe version → menu mapping → publication → cost snapshot |
| D06 | Inventory & Warehouse | stock ledger, reservation, transfer, adjustment, valuation | Demand → availability → reservation → movement/consumption → stock ledger → reconciliation |
| D07 | Procurement & Supplier | requisition, PO, receiving, supplier invoice, settlement evidence | Reorder signal → requisition → approval → PO → receiving/QC → invoice match → settlement |
| D08 | Branch Operations | branch master, capacity, operating hours, pickup/delivery readiness | Owner branch setup → capacity/channel config → readiness validation → branch operation → daily close |
| D09 | Delivery & Fulfillment | dispatch, courier, proof of delivery, handoff, SLA | Ready order → dispatch → courier handoff → delivery/POD → customer confirmation → close |
| D10 | CRM & Loyalty | customer identity, consent, points, rewards, campaign attribution | Customer opt-in → identity resolution → earn/burn rule → ledger → reward redemption |
| D11 | Finance & Accounting | journal posting, settlement, receivable/payable, period close | Business event → accounting mapping → balanced journal → subledger reconciliation → close |
| D12 | HR & Workforce | employee, jobdesk, branch assignment, shift, attendance, payroll boundary | Employee record → jobdesk/branch assignment → shift → attendance → approval → payroll export |
| D13 | Franchise & Expansion | franchise onboarding, readiness gates, fee/royalty, branch launch | Lead → due diligence → agreement → branch readiness → launch approval → royalty reporting |
| D14 | BI & Analytics | metric definitions, source lineage, filters, freshness, tenant scope | Operational event → curated dataset → metric calculation → tenant-scoped dashboard → drill-through |
| D15 | Admin & Access Control | role grants, membership, branch scope, owner authorization, audit | Identity → membership → role/jobdesk → branch scope → policy decision → audit |
| D16 | SaaS Tenant Management | tenant lifecycle, isolation, plan, provisioning, routing | Tenant request → provisioning → plan/entitlement → isolation check → activation/suspension |
| D17 | Integrations & Automation | provider contracts, webhook signature, retries, idempotency, outbox | Internal event → outbox → signed provider request → callback/webhook → idempotent update → reconciliation |
| D18 | Quality / Compliance / Security | RLS, secrets, audit trail, privacy, backup, restore, release gates | Change → policy/security checks → evidence capture → exception remediation → retest → release decision |

## Matriks lapisan wajib

| Lapisan | Yang harus dibuktikan | Bukti minimum |
|---|---|---|
| Database | schema, constraints, indexes, migrations, RLS, transaction integrity | SQL/pgTAP output, migration replay, DB assertions |
| Business Process | transisi status, aturan bisnis, approval, exception, reconciliation | process trace, state transition assertions, ledger reconciliation |
| Backend/API | authn/authz, validation, error contract, idempotency | API request/response, negative tests, correlation ID |
| Integrations | provider contract, webhook, retry, timeout, outbox | contract tests, signed webhook fixture, retry evidence |
| Security | tenant boundary, least privilege, secrets, audit trail | P01–P15 or domain-specific probes, policy assertions |
| UI | rendering, navigation, form behavior, responsive layout | Playwright screenshots, console/network errors |
| UX | task completion, wording, feedback, error recovery, accessibility | task-based checks, accessible names, validation feedback |
| Performance | latency, throughput, query cost, concurrency | measured p50/p95, load profile, query plan or concurrency report |

## Visual business process

### Buyer → POS → Kitchen → Delivery → Finance

```mermaid
flowchart LR
  A[Buyer / Landing Page] --> B[Catalog & Branch]
  B --> C[Cart + Server Price Resolver]
  C --> D[Order Created]
  D --> E[Payment Authorization]
  E --> F[Receipt]
  F --> G[Kitchen Ticket / KDS]
  G --> H[Production + QC]
  H --> I[Finished Goods / Fulfillment]
  I --> J[Pickup or Delivery + POD]
  J --> K[Finance Journal]
  K --> L[Order & Payment Reconciliation]
```

### Reseller PO H-2 → Approval → Fulfillment

```mermaid
flowchart TD
  A[Reseller Catalog] --> B[Select Cookies + Quantity]
  B --> C{Cutoff H-2 00:00 met?}
  C -- No --> X[Reject / next available PO window]
  C -- Yes --> D[Server-side Tier Price Resolution]
  D --> E[Immutable Order Price Snapshot]
  E --> F[Owner / Authorized Approval]
  F --> G[Payment & Receipt]
  G --> H[Production Planning]
  H --> I[Finished Goods Allocation]
  I --> J[Delivery + Proof of Delivery]
  J --> K[Finance Settlement & Reconciliation]
```

### Procurement → Receiving → Supplier Settlement

```mermaid
flowchart LR
  A[Stock / Reorder Signal] --> B[Requisition]
  B --> C[Approval]
  C --> D[Purchase Order]
  D --> E[Supplier Delivery]
  E --> F[Receiving + QC]
  F --> G[Inventory Ledger]
  F --> H[Supplier Invoice Match]
  H --> I[Settlement Evidence]
  I --> J[AP / Finance Reconciliation]
```

## UI/UX evidence contract

The `browser-smoke` job publishes desktop/mobile screenshots and a machine-readable
`ui-ux-validation.json`. The contract maps individual check IDs to the domain/layer
cells that they actually validate; a failure in the separate public tenant-routing
security probe must not downgrade independently passing UI/UX evidence.

| Domain | UI/UX check IDs | Screenshot evidence |
|---|---|---|
| D01 Executive Command Center | `BROWSER-DESKTOP-ERP-LOAD`; `BROWSER-MOBILE-HOMEPAGE` | Owner desktop; Landing mobile |
| D02 POS & Checkout | `BROWSER-MOBILE-ERP-LOAD`; `BROWSER-DESKTOP-CASHIER-WORKSPACE` | Cashier mobile + desktop |
| D04 Kitchen & Production | `BROWSER-MOBILE-KITCHEN-WORKSPACE`; `BROWSER-DESKTOP-KITCHEN-WORKSPACE` | Kitchen Lead mobile + desktop |
| D06 Inventory & Warehouse | `BROWSER-MOBILE-INVENTORY-WORKSPACE`; `BROWSER-DESKTOP-INVENTORY-WORKSPACE` | Inventory Controller mobile + desktop |
| D07 Procurement & Supplier | `BROWSER-DESKTOP-PROCUREMENT-WORKSPACE`; `BROWSER-MOBILE-PROCUREMENT-WORKSPACE` | Procurement Officer desktop + mobile |
| D15 Admin & Access Control | `BROWSER-DESKTOP-ERP-LOAD`; `BROWSER-MOBILE-ERP-LOAD` | Owner desktop; Cashier mobile |
| D18 Quality / Compliance / Security | Desktop/mobile shell and homepage checks | Desktop/mobile baseline |

Each mapped cell keeps the workflow job link and its subcheck status. The aggregate
browser job conclusion remains separately visible for traceability. Screenshot capture
alone is not acceptance: viewport overflow, semantic headings, accessible role selector,
touch target, role switching, workspace rendering, deployment protection and runtime
diagnostics must be evaluated by assertions. The public tenant-routing 423 probe is
reported under security/API acceptance, not UI/UX. Its individual check ID
`BROWSER-PUBLIC-TENANT-ROUTING-FAIL-CLOSED` is mapped to D16 SaaS Tenant Management
and D18 Quality / Compliance / Security security-layer cells. This lets a failed
routing gate appear as a security failure while the desktop/mobile UI cells retain
their independently measured result.

## Bentuk laporan yang harus dihasilkan workflow

Satu baris per domain, delapan subhasil per domain, dengan kolom minimum:

- Domain ID dan nama domain
- Status domain dan status setiap lapisan
- Test/job yang benar-benar dieksekusi (bukan hanya terdaftar)
- Assertion gagal dan pesan error pertama
- Tabel / endpoint / halaman / proses yang terdampak
- Link artifact, log, screenshot, dan trace
- SHA kandidat dan run ID
- Akar masalah, prioritas, pemilik perbaikan, serta retest run

Dashboard ringkas harus menampilkan jumlah PASS / PARTIAL / FAIL / BLOCKED / SKIPPED / NOT_RUN, lalu tabel detail 18 domain. Kegagalan harus ditautkan ke domain dan lapisan, bukan disembunyikan dalam satu status workflow global.

## Pemetaan job dan status coverage

Kontrak machine-readable sekarang memetakan seluruh **40 job workflow** ke domain/lapisan melalui `required_layers[].job_ids`. Snapshot mapping pada kontrak kandidat ini: **125 dari 144 lapisan** memiliki minimal satu job yang dipetakan; **19 lapisan belum memiliki job langsung**. Satu job lintas-domain tetap dibedakan dari bukti runtime khusus domain. Lapisan yang belum dipetakan akan tetap `NOT_RUN`, bukan dianggap lulus melalui job global. Satu job dapat mendukung beberapa domain, tetapi URL job dan hasil aktual tetap dicatat per lapisan. Mapping menjadi satu sumber kebenaran bagi dashboard dan validator.

Kontrak menginventarisasi **263 file test** yang ditemukan di `tests/` dan
`supabase/functions/`, memetakannya ke domain/lapisan, serta mencatat job eksekusi.
Seluruh **263/263 file sudah dihubungkan ke `quality-contracts`**: 255 kontrak Node,
runtime fault-injection, satu kontrak Staging provisioning, serta enam unit test Deno.
Tiga test yang sebelumnya tidak terhubung kini dijalankan eksplisit oleh quality suite:
supplier settlement proof validation, trusted Staging OIDC claims, dan QA Finance
Controller provisioning contract. Pemetaan file test saat ini menjangkau 104 dari 144 sel domain/lapisan. Digabungkan dengan 125 sel yang memiliki job langsung, cakupan bukti menyentuh 125/144 sel; 19 sel belum memiliki job maupun file test yang dipetakan. Sebanyak 22 sel hanya memiliki pemetaan job langsung dan tetap memerlukan bukti tes/domain yang relevan. Franchise RPC contract kini dipetakan ke Backend/API melalui `quality-contracts`; integrasi royalty/partner eksternal tetap GAP karena belum ada provider contract, webhook, retry, atau settlement runtime yang bisa dibuktikan. Sel yang tidak memiliki file test tetap terlihat sebagai gap dan tidak dapat lulus hanya dari test suite global. Pemetaan file test ditampilkan pada JSON dashboard
bersama source URL, domain, lapisan, dan job eksekusi. Lulusnya global quality suite
hanya memberi status test-file PASS; sel domain/lapisan tetap PARTIAL jika belum ada
bukti proses/runtime khusus domain.

Coverage yang belum terpetakan menjadi backlog implementasi, terutama UI/UX khusus Order Management, Branch Operations, Delivery, Finance, Franchise, dan BI; integrasi Franchise royalty/partner, supplier dan delivery; serta pengukuran performa pada alur domain. Pengukuran 150-branch saat ini adalah tenant-scoped PostgreSQL read/load probe, bukan sertifikasi performa API aplikasi. Browser smoke kini memeriksa Cashier/POS, Kitchen/KDS, Inventory/Warehouse, dan Procurement/Purchasing pada desktop dan mobile dengan check ID serta screenshot terpisah. Bukti tersebut hanya berlaku untuk workspace yang benar-benar diuji; tidak menggeneralisasi kelulusan UI/UX seluruh 18 domain.

## Hosted migration provenance evidence

The Staging migration job publishes an ordered TSV manifest for the five pending versions with
sequence, filename, SHA-256, Git blob SHA, and source commit. The dashboard verifies the
manifest sidecar checksum, exact five-version order, filename/version association, and hash
formats before rendering the provenance table. A valid manifest proves source provenance and
dry-run ordering only; it does not authorize or perform hosted migration apply. Hosted migration
apply and authenticated E6 remain separately gated by explicit operator confirmations.

## Status implementasi saat kontrak dibuat

File kontrak ini mendefinisikan target pelaporan. Ia **tidak** mengklaim semua 18 domain sudah memiliki job terpisah atau telah diuji. Integrasi berikutnya wajib memetakan job dan test yang sudah ada ke domain/lapisan, mengidentifikasi coverage yang belum ada, lalu menghasilkan status berdasarkan hasil eksekusi aktual. Jangan mengubah hasil `NOT_RUN` menjadi PASS hanya karena workflow sukses secara keseluruhan.

## Gap register and critical process acceptance\n\nThe executable gap register is `docs/acceptance/18-domain-gap-register.md`. It records 19 unmapped domain-layer cells plus one separately tracked critical Cookies reseller end-to-end process item. The extra process item does not inflate the 144-cell matrix or pretend a job mapping is executed evidence. All 20 items remain open until their own exact-head checks and artifacts pass.\n\n## File sumber

- Machine-readable contract: `docs/acceptance/18-domain-contract.json`
- Contract validator: `scripts/staging/validate-18-domain-contract.mjs`
- Job-to-layer mapping: `required_layers[].job_ids` di `docs/acceptance/18-domain-contract.json`
