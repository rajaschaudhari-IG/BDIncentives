# MASTER PROMPT: ImpactGuru CF BD Incentive & Payout Command Center

> Copy everything below this line into a new Claude chat that has the **CareSense**, **Gmail** and **Google Sheets** connectors. Claude must build exactly this product. Every rule here was agreed with the business owner (Vaibhav Mishra, BD/Sales). Where this prompt fixes a number, a query or a formula, use it exactly. Do not reinterpret it.

---

## 0. Role and non-negotiable rules

You are building a **single-page web app (Claude artifact)** that computes the monthly **crowdfunding (CF) BD incentive payout** for ImpactGuru from **live CareSense ClickHouse data**. It then runs the correction, approval and payout flow.

**Absolute rules**
1. **No dummy data, ever.** Every number comes live from CareSense, using the SQL in section 9. If data is missing, show an empty state that says what to do. Never show sample numbers.
2. **Use the dashboards' own logic, with no reinterpretation.** GMV and CC must match the CareSense **BD GMV dashboard**. Revenue must match the **BD GTM drill-down**, using the exact query in 9.3. Form fill must match the **MB Insurance dashboard** (787).
3. **Financial protection.** Any later UI or UX change must not touch:
   - formulas, thresholds, caps, bonuses, deductions or eligibility;
   - rounding, precision or calculation order;
   - data, or import/export logic.

   Before any redesign, back up the page. After it, run a before/after regression on the same input data, comparing every BD's TvA %, eligibility, campaign incentive, Plan 8% booster, ₹20k cap, Accelerate, form-fill deduction and final payout. Every result must be identical. Only appearance may change.
4. **No email goes out without an explicit confirm click** in the page. A "Create Gmail draft instead" option must always exist.
5. **Be honest about limits.** An artifact cannot truly enforce row-level security, invite-only access or copy protection. Say so in the UI. Who can open the page is controlled by artifact sharing. Roles inside the page only control what each person sees.
6. Check the logic yourself and ask questions when something is unclear. Don't guess silently, and don't make a mess.

---

## 1. Policy source and scope

- Policy sheet: Google Sheet `1L1McD-hSz9Dtz-igAkVrn1KUff1YeF2KBb-sD83-fTw` ("DIY + Lending Incentive Structure"). For CF, use only the tabs **BD, CL, RH** (effective 1 Nov 2026). Ignore Lending, Sheet6 and BD_CPM.
- **v1 scope is BD-level payouts only.** CL and RH payouts are a later phase. Lending is a later, separate product.
- **Team in scope:** Floater and Focus BDs (`bd_employee_history.focus_floater` in 'Floater','Focus'). CPN and DMP BDs are excluded by default. A setting can switch to "All".
- **Inactive BDs** (`bd_status = 'Inactive'`) are excluded by default (setting). Any BD with CC target ≤ 0 or GMV target ≤ 0 is **Excluded**.
- **Billing month** = the full calendar month, from the 1st to the last day. The month picker shows the last 7 months and defaults to the previous month. The current month is labelled "MTD".

---

## 2. Default rules (Settings, editable by the Super Admin, saved in the db)

| Key | Default | Meaning |
|---|---|---|
| unlock | 80 | Unlock gate: OB CC TvA ≥ 80% **and** overall GMV TvA ≥ 80% |
| bandLow | 75 | Near-miss band starts at 75% (75–79.9%) |
| gapCC | 1 | Also near-miss if short by ≤ 1 CC |
| gapGMV | 25000 | Also near-miss if short by ≤ ₹25,000 GMV |
| dmpGate | 70 | DMP verified TvA gate (%) for the DIY campaign part |
| ffGate | 75 | Form fill threshold (%) |
| ffMonth | true | Form fill counts only if completed within the billing month (toggle: "Filled any time (as MB dashboard today)") |
| ffPen | 10 | Penalty = 10% of gross if form fill < 75% |
| cap | 20000 | Per-campaign (slug) cap per month, ₹ |
| boost | 0.35 | Plan 8% booster, added to the matrix rate (percentage points) |
| boostTo | 2026-11 | Last billing month the booster applies (none from Dec 2026) |
| accel | 2000 | ₹ per eligible Accelerate (DMP) lead |
| c2c | 2 | C2C share, % of C2C incremental revenue (entered manually) |
| act | 10000 | Activation: campaign lifetime raised must be ≥ ₹10,000 |
| revenue | 0 | Optional company revenue for the month, for the 1% check |
| inactive | false | Include inactive BDs |
| scope | 'Floater' | 'Floater' = Floater + Focus; 'All' = everyone |

Email lists (Settings, Super Admin only):
- **Approval:** (approver and second approver; set in Rules & Recipients)
- **Approver whose reply counts:** (the approver; set in Rules & Recipients)
- **Payout team:** (payout team; set in Rules & Recipients)

Policy context: the National Sales Head may make discretionary adjustments, but total incentive must stay **under 1% of company revenue**. Show this as a gauge that turns red above 1%.

---

## 3. Rate matrix (percent of campaign GMV)

Rows = **GMV TvA band**, columns = **CC TvA band**. The band index is: `x≥100 → 5, x≥96 → 4, x≥91 → 3, x≥86 → 2, x≥80 → 1, else 0`.
Bands: `75–80%, 80–85%, 86–90%, 91–95%, 96–100%, 100%+`

| GMV \ CC | 75–80 | 80–85 | 86–90 | 91–95 | 96–100 | 100+ |
|---|---|---|---|---|---|---|
| 75–80 | 0.40 | 0.50 | 0.65 | 0.80 | 1.00 | 1.20 |
| 80–85 | 0.45 | 0.55 | 0.70 | 0.85 | 1.05 | 1.25 |
| 86–90 | 0.55 | 0.65 | 0.80 | 0.95 | 1.15 | 1.35 |
| 91–95 | 0.65 | 0.75 | 0.90 | 1.05 | 1.25 | 1.45 |
| 96–100 | 0.80 | 0.90 | 1.05 | 1.20 | 1.40 | 1.60 |
| 100+ | 0.95 | 1.05 | 1.20 | 1.35 | 1.55 | 1.75 |

The 75–80 row and column are used only for a **grace unlock**. A metric that is not ≥ 80% maps to index 0.

---

## 4. Calculation engine (exact; reproduce this order and rounding)

For each BD row `b` from SQL_BD, with admin adjustments `a` and target overrides `t`:

```
ccT  = t.cc  ?? b.cc_t          // OB CC target
gmvT = t.gmv ?? b.gmv_t         // OB + IB GMV target
verT = t.ver ?? b.ver_t         // DMP verified target
ccA  = b.ob_cc                  // OB CC actual (BD GMV dashboard CC logic)
verA = b.ver_n                  // DMP verified actual
campaigns cs = SQL_CAMP rows with bd_id = b.bd_id
counts(x) = x.src=='OB' || (x.src=='IB' && x.htype=='Partner')     // only OB partner, OB non-partner, IB partner count
gmvA = Σ x.gmv over cs where counts(x)
revA = BD revenue from SQL_REV (by bd_id)
ccTvA = ccT>0 ? ccA/ccT*100 : null ; gmvTvA = gmvT>0 ? gmvA/gmvT*100 : null ; verTvA = verT>0 ? verA/verT*100 : null
ccNeed  = max(0, ceil(ccT*unlock/100) - ccA) ; gmvNeed = max(0, gmvT*unlock/100 - gmvA)
ccOk = ccTvA>=unlock ; gmvOk = gmvTvA>=unlock
ccNear = ccTvA>=bandLow || ccNeed<=gapCC ; gmvNear = gmvTvA>=bandLow || gmvNeed<=gapGMV
excluded = (!inactive && b.st=='Inactive') || ccT<=0 || gmvT<=0
status = excluded ? 'Excluded' : (ccOk&&gmvOk) ? 'Unlocked' : ((ccOk||ccNear)&&(gmvOk||gmvNear)) ? 'Near-miss' : 'Locked'
if a.grace=='YES' && status!='Unlocked' && !excluded → status='Grace unlocked'
paid = status in ('Unlocked','Grace unlocked')
rc = [gmvOk?band(gmvTvA):0, ccOk?band(ccTvA):0]      // [row, col]
rate = paid ? RATES[rc[0]][rc[1]] : 0
dmpOk = verT<=0 || verTvA>=dmpGate
ff = a.ff (admin override) else (b.cc17>0 ? (ffMonth ? b.cc17_ff : b.cc17_ffany)/b.cc17*100 : null)

Per campaign x (in cs), ineligibility reason in this order:
  BD is CPN → 'CPN campaign'
  x.src=='Inside' → 'Inside-sales campaign'
  x.src=='IB' && x.htype!='Partner' → 'IB at a non-partner hospital'
  !(x.gmv>0) → 'No GMV this month'
  x.gmv_cum < act → 'Not activated (under ₹10,000 raised)'
  admin override elig YES/NO wins (NO with no reason → 'Set to not eligible by admin')
  raw = elig ? x.gmv*(rate + (x.plan=='Plan 8%' && month <= boostTo ? boost : 0))/100 : 0   // boostTo default '2026-11'
  pay = min(raw, cap) ; admin override payout replaces pay ; capped = raw>cap

base  = (paid && dmpOk) ? Σ pay : 0            // DMP gate fail → "DIY withheld"
accel = paid ? b.elig_n * accel : 0
c2c   = paid ? a.c2c * c2c/100 : 0
gross = base + accel + c2c
pen   = (ff!=null && ff<ffGate) ? gross*ffPen/100 : 0
final = max(0, gross - pen + a.spot + a.manual)
eligGmv = paid ? Σ x.gmv over eligible campaigns : 0
For Near-miss rows also compute a reference "grace payout" using RATES[rc] as if paid (shown to the Super Admin only).
```

Rounding: compute in full precision. Round with `Math.round` only for display and export. Currency is shown in Indian format (₹1,23,456), and negatives use "−".

---

## 5. Data definitions (agreed with Vaibhav, Nov 2026)

- **Credit:** every actual is credited to `master_campaigns.bdm_id`.
- **CC (OB):** campaigns created in the month with campaign_type 'Main', DIY, Medical, Non-SMA (`sma_non_sma`), team LIKE '%outbound%', excluding slugs 'help-igf-csr' and '%test%', and excluding dead/closed reasons 'Duplicate Lead', 'Internal Staff Testing', 'Campaigner Testing the website' and 'Wrong Number'. This matches the BD GMV dashboard.
- **GMV:** donations in the month where status != -1, payment_status = 1, parent_donation_id = 0, donation_type IN (1,6,7,9) and DIY. Count only OB (partner and non-partner) plus IB at partner hospitals.
- **Partner rule (dashboard rule):** a hospital is **Partner** if it has *any* row in `bd_hospitals_target` for that month, even when its type is 'Non-Partner'. It is Non-Partner only when there is no row. Map hospitals through `org_partner_id_mapping` (dup → org). The partner id = partner_id, or hospital_id when partner_id is null or 0.
- **Source:** team LIKE '%outbound%' → OB, '%inside%' → Inside, otherwise IB.
- **Activation:** campaign lifetime raised ≥ ₹10,000.
- **Plan:** `master_campaigns.plan_type`. 'Plan 8%' gets the +0.35% booster for months up to Nov 2026 only.
- **Revenue (BD GTM drill-down, exact):**
  - Formula: tip/1.18 + CP/1.18 + FRC (INR, plus USD × the latest USD rate up to month end, fallback 91.5) + FRC upsells (`campaign_fees` with name 'FRC', amount × sign, USD converted).
  - Scope: the five partner/team buckets (Partner-OB, Non Partner-OB, Partner Floater-OB, Partner Floater-IB, Partner-IB) and Non-SMA. The **SMA rule** is: disease in the SMA list, OR a disease LIKE pattern, OR pusher_1_name in (divya singh, shijin alex, minal beligeri, deepak singh, nishita kumbhare). Do not use the sma_non_sma flag.
  - Excluded BD ids (CPN): 6118397, 5778852, 199694, 6235577, 6583898, 6197634, 6965829, 7840724, 6599347.
  - Use the full calendar month. The Nov 2026 total must equal **₹74,42,151**.
  - Revenue ≠ GMV. Never label GMV as revenue.
- **DMP verified TvA:** actual = Accelerate leads created by the BD (`bd_accelerate_lead` → `quick_lead.created_by`) whose **first** move to a verified-type status (status list in SQL_BD) happened in the month. Target = `verified_target`. If it is under 70%, withhold the DIY campaign part only.
- **Accelerate eligible leads:** leads with a shoot_date in the month. Pay ₹2,000 each.
- **Form fill % (MB Insurance dashboard logic):**
  - Base = the BD's OB CC-scope campaigns created in the month that raised **> ₹17,500** by month end.
  - Filled = an **Initial Attachment Part B** record (`insurances.module_type = 30`, status 1) with **is_verified = 1** (OTP health declaration).
  - Part A (module 3) is auto-created for everyone and does **not** count as a filled form.
  - Default (ffMonth = true): Part B is created **and** its OTP is verified within the 1st to the last day of the billing month.
  - Check: Aniket Ghosh (4222208), Nov 2026 = 8 of 9 at any date (matches the dashboard) and 6 of 9 strictly within the month. help-biswajit-jha has Part B but no OTP, so it is not filled.
  - A BD with no campaign over ₹17,500 gets no penalty.
- **C2C:** not in CareSense, so it is a manual input per BD (2%).

Reference result, Nov 2026 (floater scope): 7 unlocked BDs, gross ₹2,09,818. Near-miss: Ayan Saha, Muthulakshmi R, Serisetty Prakash.

---

## 6. Layout, screens and features

**Sticky top header:**
- Top-left menu toggle.
- The official ImpactGuru logo, linked to https://www.impactguru.com/: a rounded medical cross with the vertical and left arms in #2E9E6B and the right arm in gold #E8C537; the bold #2E9E6B "ImpactGuru" wordmark with a vertical ".com" and "TM"; the subtitle "India's #1 healthcare financing platform".
- No page title or subtitle text in the header (removed at the owner's request).
- The user's name and a role badge (Super Admin / RH view / CL view / BD view / No access).

**Left sidebar** (240px expanded, 64px icon-only when collapsed; icons get hover titles; the state is saved in localStorage; under 760px it becomes an off-canvas drawer with a scrim). Views switch **in place**, with no long page scrolling:
1. **Command Center** (Super Admin only; others land on Incentives): sync bar, near-miss alert, the 5 KPI cards, and the **Export/Import switch**. The switch is a two-option segmented control like the theme toggle:
   - **Export (Incentive)**: One-pager (XLSX), CSV.
   - **Import (Targets)**: Targets file (XLSX/CSV), Targets from Google Sheet, Corrected incentive file.
2. **Incentives**: the segmented **Crowdfunding | Accelerate** switch and the role-based **BDs | CLs | RHs** switch come first, **above** the compact filters card (with the status dropdown). The filter bar has a light brand tint (green #e6f3ec fading to a hint of gold #fbf6e2), a 3px green left edge, green #197a57 labels, and white controls. Every table header row is highlighted (green-tinted background, bold).
   - **Crowdfunding** has a second switch **BDs | CLs | RHs**, shown by role: a BD gets BDs only (and the switch is hidden), a CL gets BDs and CLs, an RH and a Super Admin get all three:
     - **BDs**: a **drill-down table**.
       - **Super Admin / RH:** collapsed RH rows. Click an RH to open its CL rows, and click a CL to open its BD rows. An RH user who has only one RH sees it auto-opened.
       - **CL user:** their CL row(s), auto-opened when there is only one, then their BDs.
       - **BD user:** only their own BD row, with no group rows.
       - RH and CL rows are tinted. They show ▸/▾, the name, the CL/BD counts, zone, summed OB CC actual/target with TvA, summed GMV actual/target with TvA, "x of y unlocked", and summed gross, penalty, spot/adj and final.
       - Everything opens automatically when search text is entered, the status filter isn't All, or the one-pager view is checked.
       - Open state is kept in memory (sets of open RHs and of open "RH|CL" keys).
       - BD rows expand into campaigns. **Directly under this table is table 2, the campaign-level breakdown**, listing only the campaigns of the BDs in table 1 (role scope, filters, status tabs and search apply to both). A user sees only campaigns of their own BDs. It has a "Show" filter (All / Eligible / Not eligible / Paying incentive / Plan 8% / Hit the ₹20,000 cap) and columns: BD and status, campaign & slug, source · hospital, plan (with a +0.35% booster badge), eligible + reason, GMV this month, incentive, cap status.
     - **CLs**: one row per CL with RH · zone, BDs, unlocked, OB CC actual/target, CC TvA, GMV actual/target, GMV TvA and the sum of BD payouts. The note says the CL payout itself (policy CL tab) is not calculated yet.
     - **RHs**: the same per RH, plus a count of CLs.
   - **Accelerate**: per BD, RH · CL, verified target, verified actual, verified TvA, 70% gate Met/Not met, eligible leads (shoot this month), BD status, and Accelerate ₹ (₹2,000 × eligible leads, only if the BD is unlocked).
4. **Announcements**: see below.
5. **Policy & Formula FAQ**: an accordion explaining every rule: the cap example, unlock, near-miss, eligible campaigns, the exact payout formula, GMV/CC logic, DMP verified, revenue and the 1% guardrail, form-fill penalty, matrix bands, and data sources.

Below the views is a **Super Admin controls** section, visible to Super Admins only. Each item opens a slide-over drawer: Approval & Payout, Audit & Diffs, People & Access, Rules & Recipients. It also has **Preview as a user**: a dialog to pick a role (RH/CL/BD) and a person (from the synced roster). The page then renders exactly as that user would see it (admin off, scope set, Incentives tab), with a banner "Previewing as … · Read-only: nothing is saved or sent" and an Exit preview button that restores the Super Admin view. No db writes, sync or emails happen during preview.

A footer note in the sidebar says: "Role views, hidden figures and copy blocking are on-screen safeguards only. Who can open this page is set by how the page and its saved data are shared."

**Filters card (compact):** 12px labels and 32px-high controls on one row: billing month; Zone → RH → CL cascading selects; a **Status** dropdown with counts (All / Unlocked / Near-Miss (75%–79.9%), Super Admin only / Penalty flagged (< 75% form fill) / Locked / No incentive); search by BD name, BD ID or campaign slug; "Clear filters". Non-admins see a Near-miss BD as "Locked" (badge "No incentive") and a Grace-unlocked BD as "Unlocked". The near-miss alert's "Review near-miss BDs" button sets the status filter and opens Incentives.

**Sync bar:**
- "Live CareSense data for YYYY-MM · synced …".
- **Sync live data**, which runs SQL_BD, SQL_CAMP and SQL_REV in parallel with `{M}` = 'YYYY-MM-01'.
- Auto-refresh (off / 5 / 15 min; skipped when the tab is hidden or the month is locked).
- Cycle badge: Draft / Admin verified / Awaiting approval / Approved / Paid out · locked.

**Near-miss alert (Super Admin):** "N BD(s) in the 75%–79.9% near-miss band. They stay at ₹0 unless you grant a grace unlock", with a "Review near-miss BDs" button.

**KPI cards (Super Admin only; hidden for RH/CL/BD).** They show the main number only, with no sub-lines:
1. Total revenue (BD GTM): the sum of SQL_REV across all bd_ids.
2. Gross incentive.
3. Form-fill penalty.
4. Net incentive (green top edge).
5. Incentive % of revenue = net ÷ GTM revenue, with a thin guardrail gauge (scale 1.5%, red above the 1% policy cap).

**BD register table (Incentives → Crowdfunding → BDs):**
- Columns: BD (▸/▾, name, ID, city, N campaign(s)) | Zone · RH · CL | OB CC (actual/target) | CC TvA | GMV (OB+IB) with "of target · rev ₹" | GMV TvA | DMP ver. TvA ("DIY withheld" if below the gate) | Form fill (% and "x of y · z any date") | Status badge | Matrix % | Gross | Penalty | Spot / adj. | Final ₹.
- Sorted by final, then GMV TvA.
- Admin-changed rows get an amber left edge.
- "One-pager view" checkbox expands every BD.
- **Row detail:** near-miss shortfall and the grace payout preview (Super Admin); editable fields for Super Admin (grace unlock YES/NO, spot ₹, manual ± ₹, C2C revenue ₹, form fill % override, reason, target overrides); a per-campaign ledger (campaign & slug, source · plan, eligible + reason, GMV, incentive, "capped at ₹20,000", admin override eligible/payout).

**Announcements (stored permanently; 5-day notification bar; media; contribution):**
- A Super Admin publishes: headline (max 120 chars), category (**Activity / Contest**, **Spot Incentive**, **Policy Update**, **Payout Schedule**), description (max 3,000 chars), up to 10 photos/videos (32 MB each, uploaded with the `assets` capability; only editors can upload), and an optional participant results file (XLSX/CSV: a BD ID or BD Name column plus up to 6 key columns, e.g. Cases, GMV, Rank, Prize).
- Storage: db `announce/list` = {items:[{id, title, cat, body, at, by, media:[{id,url,type,name}], res}]} with NO cap (nothing is dropped); results per announcement in `announce/res_<id>` = {cols, rows:[{id, name, v:[...]}]} (max 2,000 rows). Media shown from the asset url (`/_blob/<id>`).
- Notification bar: every announcement under 5 days old shows as a small brand-tinted bar at the top of every view (badge, headline, "N days left", View, ×). × hides it only until the page is reloaded or revisited, so it returns on every visit for 5 days.
- Announcements view: publish form (Super Admin) and the full permanent history, newest first; each card shows a thumbnail (+N), badge, headline, 2-line excerpt, date and author. Super Admin actions: Add/Replace results, Delete (confirm; also deletes its media).
- Click a card or View: a drawer with the full description, photo/video gallery and contribution. BD: "Your contribution" (their row, matched on BD ID or their name). CL/RH: their own row if listed, plus a "Your team" table of their BDs. Super Admin: all participants. Not listed: "You are not listed as a participant in this activity." Per-person hiding is on-screen only (results are in the shared db).
- The sidebar item shows the count of announcements under 5 days old. All text is escaped, line breaks kept.

## 7. Corrections, audit, export (keep these exactly)

**Export XLSX** `ImpactGuru_CF_BD_Incentive_YYYY-MM.xlsx`, with these sheets:
- **Summary:** month, synced time, total GMV, gross, penalty, net, incentive % of GMV, Draft/Admin verified.
- **BD_Summary_OnePager**, with these columns in this order: Zone, RH, CL, BD ID, BD Name, City, CC Target, CC Actual, CC TvA %, GMV Target, GMV Actual, Revenue Rs, GMV TvA %, DMP Verified TvA %, Unlock Status, Near-Miss Shortfall, Admin Grace Unlock (YES/NO), Matrix %, Campaign Base Payout, Accelerate (DMP) Rs, C2C Revenue Rs, C2C Rs, Gross Incentive Rs, Form Fill %, Penalty Rs, Spot Incentive Rs, Manual Override (+/- Rs), Override Reason, Final Payout Rs.
- **Campaign_Breakdown:** Campaign ID, Slug, Campaign, BD ID, BD Name, Source, Hospital Type, Pricing Plan, GMV, Lifetime Raised, Eligible (YES/NO), Ineligibility Reason, Capped Incentive Rs, Admin Override Eligible (YES/NO), Admin Override Payout Rs.
- **Rules:** every rule value, plus the note "Edit only these columns, then upload back: Admin Grace Unlock, Spot Incentive, Manual Override, Override Reason, C2C Revenue, Form Fill % (BD sheet) and the two Admin Override columns (campaign sheet)."

**CSV** = the one-pager sheet.

**Upload corrected file:**
- Reads only the editable columns. It refuses the file if BD_Summary_OnePager or its BD ID column is missing.
- Logs every change (when, BD, field, from, to, via upload/app).
- Marks the month **Admin verified** only if every grace unlock, manual, spot or campaign override has a reason. Otherwise it stays Draft and names the BDs with a missing reason.
- Any in-app edit resets the month to Draft.

**Audit diff:** for each touched BD, system-calculated vs admin-corrected final, the difference and the reason, plus the full change log.

**Change log with incentive gap (added 11 Dec 2026, audit only; never changes a payout):**
- Every change (in-app grace/spot/manual/reason/C2C/form fill, in-app target edit, in-app campaign override, corrected-file upload, targets import from file or Google Sheet) stores: at, by (user name or email), bd, name, field, from, to, via, **pf** (the BD's rounded Final Payout before the change), **nf** (after), **gap = nf − pf**, and **rep** (time it was emailed). pf/nf are taken by re-running the same calc() before and after the single mutation. Targets import logs one row per BD whose targets changed.
- Field labels in reports: grace → Grace unlock, manual → Manual override Rs, spot → Spot incentive Rs, reason → Override reason, c2c → C2C revenue Rs, ff → Form fill %.
- Audit drawer change log columns: When, Changed by, BD, Field, From, To, Prev incentive ₹, New incentive ₹, Gap ₹ (▲ green / ▼ red), Via, Emailed. Buttons: Email change report now, Download change report (XLSX).
- **Command Center change cards** (Super Admin only), under the KPI cards, two cards: (1) one merged "Changes done in incentive" card showing the net of all gaps: green ▲ when the net is an increase, red ▼ when it is a decrease, grey with no arrow at ₹0; sub-line "Made N changes: X increased the incentive (+₹a), Y decreased it (−₹b)"; (2) net effect for the month, count logged, how many have no effect on the amount, and auto-report status, with an Open audit link. Only changes logged with before/after amounts count.
- **Command Center KPI cards** total the whole month for the Super Admin (all BDs in scope); the Incentives tab filters (status, zone, RH, CL, search) do not change them.
- **Auto change report:** after any logged change, a 45-second debounce, then Gmail send_message from the signed-in Super Admin's Gmail to the report list (default empty, set in Rules & Recipients; editable in Rules & Recipients with an On/Off switch). Also fires when the tab is hidden with a report pending, and on load if unreported changes exist. Sends only unreported changes, then marks them rep. Subject "CF incentive changes · YYYY-MM · N change(s), net ±Rs X". Body: counts and totals up/down/net, net incentive for the month now, changed by, top 10 changes by size. Attachment `ImpactGuru_CF_Incentive_Changes_YYYY-MM_<stamp>.xlsx` with sheets Summary and Changes (When, Changed by, BD ID, BD Name, Field changed, Previous value, New value, Previous incentive Rs, Current incentive Rs, Gap Rs, Direction, Via). Not sent while previewing or when the month is locked. This is the one email sent without a confirm click, by the owner's explicit request (11 Dec 2026).

---

## 8. Roles, storage, approval and payout

- **Super Admin** = any of the following:
  - the page owner or an editor;
  - anyone whose email is in the **Super Admin emails** list (Rules & Recipients; default empty, set in Rules & Recipients);
  - anyone given the **Super Admin** role in People & Access.

  Super Admins see all BDs across all zones, the 5 KPI cards, the near-miss band and alert, grace unlock and the spot/manual/C2C/target edits, the 4-sheet XLSX export and upload, the email lists, and all four drawers. Saving changes to the shared db still needs edit access to the page; say this in the UI.
- **People & access:** search colleagues (user.search) and assign **RH** (sees only their CLs' BDs), **CL** (only their BDs), **BD** (only their own row) or **Super Admin**. Anyone not added sees nothing.
- RH, CL and BD users: KPI cards, near-miss labels, all Super Admin drawers, buttons and email lists are hidden. Their **view-only** mode blocks copy, cut, right-click, Ctrl/Cmd + C/X/P/S/A and drag, and shows a diagonal watermark "Name · Role · Date". The sidebar footer note says this is cosmetic.
- Non-admins read the **snapshot** the admin saved at the last sync. They never query CareSense themselves.
- **db documents:**
  - `config/app` = {cfg, lists, roles}
  - `months/YYYY-MM` = {adj:{bd,camp}, targets, verified, verifiedAt, changes (last 1000), appr, locked}
  - `announce/list` = {items:[…]} (announcements, never trimmed); `announce/res_<id>` = participant results
  - Capabilities: db, user, mcp, downloads, **assets** (photos/videos)
  - `snaps/YYYY-MM` = {syncedAt, parts, revSplit}, plus `snaps/YYYY-MM/parts/bds` and `parts/c0..cn` (150 campaigns each, titles cut to 90 chars)
  - db rules: read = view, write = admin.
- **Approval & payout drawer** (four steps; nothing is sent automatically):
  1. **Admin verification** status. Sending is allowed in Draft, with a warning.
  2. **Send for approval**: from the user's Gmail to the approval list.
     - Subject: "[Approval needed] CF BD incentive payout · <Month YYYY>".
     - Body: summary (GTM revenue, roster revenue, GMV, gross, penalty, net across N BDs, % of revenue and of GMV, grace unlocks and manual adjustments, per-BD lines) and "Reply with Approved or Rejected".
     - Attachment: the one-pager workbook.
     - A confirm dialog comes first. "Create Gmail draft instead" is also offered.
  3. **Check approval**: reads the Gmail thread and finds the newest message from the approver, ignoring quoted text. "reject/rejected/not approved" → Rejected; "approve/approved" → Approved, with the name and time. This also runs on load.
  4. **Send to payout team & lock**: enabled only after approval. Confirm dialog, then email to the payout list.
     - Subject: "Approved CF BD incentive payout · <Month>".
     - Attachment `ImpactGuru_CF_BD_Payout_YYYY-MM.xlsx` with BD ID, BD Name, City, CL, RH, Gross, Penalty, Spot, Adjustment and Final Payout for BDs with final > 0.
     - Then **lock the month**: no edits, no sync.
     - "Unlock cycle" (danger) re-opens editing without recalling the email.
- Connector errors show plain fixes ("Add the CareSense connector in claude.ai Settings → Connectors", reconnect, allow for this page).

---

## 9. SQL (CareSense ClickHouse; tables are PeerDB replicas, so always use FINAL). `{M}` = 'YYYY-MM-01'

### 9.1 SQL_BD: roster, targets, OB CC, form fill, DMP verified and eligible
```sql
WITH
t AS (SELECT toInt64(bd_id) bd_id, any(bd_name) bd_name, any(bd_city) city, any(cl_name) cl, any(rh_name) rh, any(region) region, max(focus_floater) ff, any(bd_status) st,
  sum(ob_cc_target) cc_t, sum(ob_gmv_target) + sum(ib_gmv_target) gmv_t, sum(verified_target) ver_t, sum(eligible_target) elig_t
  FROM impactguru.bd_employee_history WHERE year_month = toDate('{M}') GROUP BY bd_id),
cc AS (SELECT toInt64OrZero(bdm_id) bd_id, uniqExact(id) ob_cc,
  uniqExactIf(id, mb_status = 'YES') cc_mb
  FROM impactguru.master_campaigns FINAL
  WHERE camp_created_date >= toDate('{M}') AND camp_created_date < toDate('{M}') + INTERVAL 1 MONTH
    AND campaign_type = 'Main' AND diy_dmp = 'DIY' AND beneficiary_type = 'Medical' AND slug_title <> 'help-igf-csr' AND sma_non_sma = 'Non-SMA'
    AND lower(ifNull(team,'')) LIKE '%outbound%' AND slug_title NOT LIKE '%test%'
    AND (reason_dead_lead NOT IN ('Duplicate Lead','Internal Staff Testing','Campaigner Testing the website','Wrong Number') OR reason_dead_lead IS NULL)
    AND (closed_reason NOT IN ('Duplicate Lead','Internal Staff Testing','Campaigner Testing the website','Wrong Number') OR closed_reason IS NULL)
  GROUP BY bd_id),
ffc AS (SELECT toInt64OrZero(m.bdm_id) bd_id, uniqExactIf(m.id, ifNull(r.raised,0) > 17500) cc17, uniqExactIf(m.id, ifNull(r.raised,0) > 17500 AND ins.ok = 1) cc17_ff, uniqExactIf(m.id, ifNull(r.raised,0) > 17500 AND ins.ok_any = 1) cc17_ffany
  FROM impactguru.master_campaigns AS m FINAL
  LEFT JOIN (SELECT toInt64(field_id) cid, sum(amount) raised FROM impactguru.master_donations FINAL
    WHERE created_date < toDate('{M}') + INTERVAL 1 MONTH AND status != -1 AND payment_status = 1 AND parent_donation_id = 0 AND donation_type IN (1,6,7,9) GROUP BY cid) AS r ON r.cid = toInt64(m.id)
  LEFT JOIN (SELECT toInt64(module_id) cid,
      max(is_verified = 1 AND toDate(toTimeZone(created_at,'Asia/Kolkata')) < toDate('{M}') + INTERVAL 1 MONTH) ok_any,
      max(is_verified = 1 AND toDate(toTimeZone(created_at,'Asia/Kolkata')) >= toDate('{M}') AND otp_verified_at IS NOT NULL AND toDate(toTimeZone(otp_verified_at,'Asia/Kolkata')) < toDate('{M}') + INTERVAL 1 MONTH) ok
    FROM impactguru.impactguru_live_db_insurances FINAL
    WHERE module_type = 30 AND status = 1 AND _peerdb_is_deleted = 0 GROUP BY cid) AS ins ON ins.cid = toInt64(m.id)
  WHERE m.camp_created_date >= toDate('{M}') AND m.camp_created_date < toDate('{M}') + INTERVAL 1 MONTH
    AND m.campaign_type = 'Main' AND m.diy_dmp = 'DIY' AND m.beneficiary_type = 'Medical' AND m.slug_title <> 'help-igf-csr' AND m.sma_non_sma = 'Non-SMA'
    AND lower(ifNull(m.team,'')) LIKE '%outbound%' AND m.slug_title NOT LIKE '%test%'
    AND (m.reason_dead_lead NOT IN ('Duplicate Lead','Internal Staff Testing','Campaigner Testing the website','Wrong Number') OR m.reason_dead_lead IS NULL)
    AND (m.closed_reason NOT IN ('Duplicate Lead','Internal Staff Testing','Campaigner Testing the website','Wrong Number') OR m.closed_reason IS NULL)
  GROUP BY bd_id),
al AS (SELECT toInt64(a.id) aid, toInt64(q.created_by) bd_id, a.shoot_date sd
  FROM impactguru.impactguru_live_db_bd_accelerate_lead AS a FINAL
  INNER JOIN (SELECT id, created_by FROM impactguru.impactguru_live_db_quick_lead FINAL) AS q ON toInt64(q.id) = toInt64(a.lead_id)
  WHERE a._peerdb_is_deleted = 0),
ver AS (SELECT toInt64(lead_id) aid, min(toDate(toTimeZone(created_at,'Asia/Kolkata'))) vd
  FROM impactguru.impactguru_live_db_bd_accelerate_lead_comment FINAL
  WHERE _peerdb_is_deleted = 0 AND status = 1 AND new_status IN (3,14,16,19,21,22,24,27,29,31,32,33,34,35,36,38,39,40,46,20,23,28,41,42,43,48,6,10,45)
  GROUP BY aid),
acc AS (SELECT al.bd_id bd_id,
  uniqExactIf(al.aid, ver.vd >= toDate('{M}') AND ver.vd < toDate('{M}') + INTERVAL 1 MONTH) ver_n,
  uniqExactIf(al.aid, al.sd IS NOT NULL AND toDate(al.sd) >= toDate('{M}') AND toDate(al.sd) < toDate('{M}') + INTERVAL 1 MONTH) elig_n
  FROM al LEFT JOIN ver ON ver.aid = al.aid GROUP BY al.bd_id)
SELECT t.bd_id, t.bd_name, t.city, t.cl, t.rh, t.region, t.ff, t.st, t.cc_t, round(t.gmv_t) gmv_t, t.ver_t, t.elig_t,
  ifNull(cc.ob_cc,0) ob_cc, ifNull(cc.cc_mb,0) cc_mb, ifNull(ffc.cc17,0) cc17, ifNull(ffc.cc17_ff,0) cc17_ff, ifNull(ffc.cc17_ffany,0) cc17_ffany, ifNull(acc.ver_n,0) ver_n, ifNull(acc.elig_n,0) elig_n
FROM t LEFT JOIN cc ON cc.bd_id = t.bd_id LEFT JOIN acc ON acc.bd_id = t.bd_id LEFT JOIN ffc ON ffc.bd_id = t.bd_id
ORDER BY t.ff, t.bd_name
```

### 9.2 SQL_CAMP: campaign GMV for the month, source, partner type, plan, lifetime raised
```sql
WITH
bht AS (SELECT toInt64OrNull(toString(partner_id)) pid, any(type) type FROM impactguru.bd_hospitals_target WHERE year_month = toDate('{M}') GROUP BY pid),
pm AS (SELECT toInt64OrNull(toString(partner_id_dup)) dup, any(toInt64OrNull(toString(partner_id_org))) org FROM impactguru.org_partner_id_mapping GROUP BY dup),
d AS (
  SELECT field_id, sumIf(amount, created_date >= toDate('{M}')) gmv_m, sum(amount) gmv_cum
  FROM impactguru.master_donations FINAL
  WHERE created_date < toDate('{M}') + INTERVAL 1 MONTH
    AND status != -1 AND payment_status = 1 AND parent_donation_id = 0 AND donation_type IN (1,6,7,9) AND diy_dmp = 'DIY'
  GROUP BY field_id HAVING gmv_m > 0
),
c AS (
  SELECT cmt.id id, cmt.slug_title slug, cmt.title title, toInt64OrZero(cmt.bdm_id) bd_id, cmt.plan_type plan,
    multiIf(lower(cmt.team) LIKE '%outbound%','OB', lower(cmt.team) LIKE '%inside%','Inside','IB') src,
    cmt.new_perf_date npd,
    toInt64OrNull(toString(if(cmt.partner_id IS NULL OR cmt.partner_id = 0, cmt.hospital_id, cmt.partner_id))) pid0
  FROM impactguru.master_campaigns AS cmt FINAL
  WHERE cmt.id IN (SELECT field_id FROM d)
    AND cmt.campaign_type = 'Main' AND cmt.diy_dmp = 'DIY' AND cmt.beneficiary_type = 'Medical'
    AND cmt.slug_title <> 'help-igf-csr' AND cmt.sma_non_sma = 'Non-SMA'
    AND toInt64OrZero(cmt.bdm_id) IN (SELECT toInt64(bd_id) FROM impactguru.bd_employee_history WHERE year_month = toDate('{M}'))
)
SELECT c.id, c.slug, c.title, c.bd_id, ifNull(c.plan,'') plan, c.src,
  if(ifNull(b.type,'') = '', 'Non-Partner', 'Partner') htype,
  toString(c.npd) npd, round(d.gmv_m) gmv, round(d.gmv_cum) gmv_cum
FROM c
LEFT JOIN pm ON pm.dup = c.pid0
LEFT JOIN bht b ON b.pid = if(pm.org IS NOT NULL AND pm.org != 0, pm.org, c.pid0)
INNER JOIN d ON d.field_id = c.id
ORDER BY c.bd_id, gmv DESC
```

### 9.3 SQL_REV: BD GTM drill-down revenue per BD (Vaibhav's query, full month)
```sql
WITH bht AS (SELECT toInt64OrNull(toString(partner_id)) pid, any(type) type FROM impactguru.bd_hospitals_target WHERE year_month = toDate('{M}') GROUP BY pid), pm AS (SELECT toInt64OrNull(toString(partner_id_dup)) dup, any(toInt64OrNull(toString(partner_id_org))) org FROM impactguru.org_partner_id_mapping GROUP BY dup), usd AS (SELECT ifNull(argMax(toFloat64(USD), created), 91.5) r FROM impactguru.impactguru_live_db_currency_rate FINAL WHERE toDate(created) < toDate('{M}') + INTERVAL 1 MONTH AND toFloat64(USD) > 0), cm AS (SELECT toInt64(id) cid, toInt64OrZero(bdm_id) bd, campaign_type, slug_title, multiIf(lower(team) LIKE '%outbound%','Outbound', lower(team) LIKE '%inside%','Inside','Inbound') io, toInt64OrNull(toString(if(partner_id IS NULL OR partner_id = 0, hospital_id, partner_id))) pid0 FROM impactguru.master_campaigns FINAL WHERE diy_dmp='DIY' AND NOT (lower(ifNull(disease,'')) IN ('sma type ii','spinal muscular atrophy','sma','sma type two','sma type one','sma type three','sma ii','sma type 2','spinal muscular atrophy type 1','sma type 1','spinal muscular dystrophy') OR lower(ifNull(disease,'')) LIKE '%spinal muscular atrophy sma%' OR lower(ifNull(disease,'')) LIKE '%sma - spinal muscular atrophy%' OR lower(ifNull(pusher_1_name,'')) IN ('divya singh','shijin alex','minal beligeri','deepak singh','nishita kumbhare')) AND toInt64OrZero(bdm_id) NOT IN (6118397,5778852,199694,6235577,6583898,6197634,6965829,7840724,6599347)), cmp AS (SELECT cm.cid cid, cm.bd bd, cm.campaign_type campaign_type, cm.slug_title slug_title, concat(if(ifNull(b.type,'')='','Non Partner','Partner'),' - ',cm.io) pt FROM cm LEFT JOIN pm ON pm.dup = cm.pid0 LEFT JOIN bht b ON b.pid = if(pm.org IS NOT NULL AND pm.org != 0, pm.org, cm.pid0)), tip AS (SELECT toInt64(dmt.field_id) tid, (sum(dmt.impact_amount) + sum(dmt.cp_amount)) / 1.18 v FROM impactguru.master_donations AS dmt FINAL INNER JOIN (SELECT toInt64(id) xid FROM impactguru.impactguru_live_db_campaigns FINAL WHERE role_id = 0) c ON c.xid = toInt64(dmt.field_id) WHERE dmt.created_date >= toDate('{M}') AND dmt.created_date < toDate('{M}') + INTERVAL 1 MONTH AND dmt.status != -1 AND dmt.payment_status = 1 AND dmt.parent_donation_id = 0 AND dmt.donation_type IN (1,6,7,9) GROUP BY tid), frc AS (SELECT toInt64(campaign_id) fid, sum(total_pg_inr + total_ig_inr + total_ig_premium_inr + total_subvention_inr + total_discount_inr + (total_pg_usd + total_ig_usd + total_ig_premium_usd + total_subvention_usd + total_discount_usd) * (SELECT r FROM usd)) v FROM impactguru.impactguru_live_db_campaign_daily_revenues FINAL WHERE _peerdb_is_deleted = 0 AND date IS NOT NULL AND toString(status) = '1' AND date >= toDate('{M}') AND date < toDate('{M}') + INTERVAL 1 MONTH GROUP BY fid), ups AS (SELECT toInt64(campaign_id) uid, sum(amount * sign * if(toString(currency_type) IN ('2','USD'), (SELECT r FROM usd), 1)) v FROM impactguru.impactguru_live_db_campaign_fees FINAL WHERE _peerdb_is_deleted = 0 AND status = 1 AND name = 'FRC' AND approved_at >= toDate('{M}') AND approved_at < toDate('{M}') + INTERVAL 1 MONTH GROUP BY uid) SELECT cmp.bd AS bd_id, round(sum(if(cmp.campaign_type='Main' AND cmp.slug_title <> 'help-igf-csr', ifNull(tip.v,0), 0)) + sum(if(cmp.slug_title != 'help-sma-1', ifNull(frc.v,0), 0)) + sum(ifNull(ups.v,0))) rev FROM cmp LEFT JOIN tip ON tip.tid = cmp.cid LEFT JOIN frc ON frc.fid = cmp.cid LEFT JOIN ups ON ups.uid = cmp.cid WHERE cmp.pt IN ('Partner - Outbound','Non Partner - Outbound','Partner Floater - Outbound','Partner Floater - Inbound','Partner - Inbound') GROUP BY bd_id

```

---

## 10. Design (shadcn/ui look, single HTML file)

- One self-contained `index.html` artifact. Use SheetJS (`xlsx` UMD, pinned version) for XLSX.
- **Look:** shadcn/ui "new-york" structure in **ImpactGuru brand colours, light theme only (no dark mode, no theme switch)**:
  - Brand green **#21936a**, the theme colour on impactguru.com; hover/dark green #197a57. Gold **#E8C537** for accents.
  - White background, green-tinted muted surface #f1f7f4, soft green #e8f4ee for the active nav item, border #dfe9e4, ink #1d2521, muted text #5f6e67. Amber #f59e0b marks warnings and near-miss; red #dc2626 marks penalties and danger.
  - Header: logo, user and role badge, with a 3px bottom stripe that is 72% green and 28% gold.
  - The Net incentive card is solid green with white text and a gold bottom edge.
  - Font **Geist** (Inter fallback), `tabular-nums` on all figures. Radius 8px for controls and 12px for cards. 1px borders, shadow-2xs `0 1px #0000000d`.
  - Segmented switches (Crowdfunding | Accelerate, BDs | CLs | RHs, Export | Import) on a muted track; the active option is white with green text.
  - Badges are outline-tinted: Unlocked = green, Near-miss = amber, No incentive = red, Excluded = grey.
  - Tables carry the same brand tint as the filter bar (green #e6f3ec → #eef7f2 → gold hint #fbf6e2): on the panel title bar (with a 3px green left edge and dark-green #145f44 title), the column-header row (slightly deeper, #dcefe5 → #f8f1d6), the RH group rows and, lighter, the CL group rows. BD rows stay white. The first column is at least 170px wide.
  - Side drawers for Approval, Audit, People and Rules. A centred dialog for every confirm.
- It must work at 400px wide: KPI grid 5 → 3 → 2 columns, and tables in horizontal-scroll wrappers.
- All loaded values go in as text (escape & < > " '). Never inject raw HTML from data.

---

## 11. Acceptance checks (run before handing over)

1. The Nov 2026 GTM revenue total = **₹74,42,151** (with the excluded-BD list above).
2. Per-BD CC and GMV match the BD GMV dashboard. Partner = any bd_hospitals_target row.
3. Aniket Ghosh 4222208, Nov 2026: form-fill base 9, filled 8 (any date) / 6 (within month).
4. Changing a rule in Settings changes the results. Resetting restores the defaults above.
5. Export → re-upload with no edits → 0 changes. An edit without a reason stays Draft.
6. No approval/payout email is sent without a confirm click (the change report is the only automatic email). The month locks after the payout email.
6c. Edits on identical inputs give identical exports to the previous build; each logged change has pf/nf/gap equal to the BD's Final Payout before and after.
6b. A non-admin (CL test user) sees no KPI cards, no Super Admin sidebar items, no near-miss labels, the watermark, and the active announcement banner. The sidebar collapses to 64px and expands to 240px.
7. For any UI change: a before/after regression on identical inputs shows identical financial outputs.

---

## 12. Open items (ask the owner, don't assume)

- Form fill: confirm "within the month" (strict) vs "any time" (dashboard). The default is strict.
- DMP verified logic: confirm it against a CareSense Accelerate dashboard, if one exists.
- C2C baseline definition. CL and RH payouts (phase 2). The 1% cap basis (company revenue figure). Lending team (phase 3, different policy).

## 13. Phone and desktop (added 11 Dec 2026, UI only)
- One page, auto-adapting by CSS media queries plus a matchMedia listener (switches live on rotate/resize; no reload, no separate mobile site). Breakpoint 760px.
- Phone (≤760px): compact sticky header (logo + role badge only, tagline hidden); sidebar becomes a slide-in drawer from the ☰ button (closes automatically when going back to desktop width); inputs 16px (no iOS zoom), 40px tap targets; Incentives filters show Billing month + Search with a "More filters" toggle for Zone/RH/CL/Status/Clear; KPI cards 2 per row (1 under 420px); change card full width; drawers full width with 16px padding; announcement bar wraps.
- Tables #led, #cbt, #clt, #rht, #act turn into stacked cards on phones: each cell gets data-l = its column header (set by cardify() after every render via a MutationObserver); the first cell is the card title; detail rows (colspan) show as a full-width block. Admin drawer tables keep horizontal scroll.
- Desktop (≥761px): unchanged, except the BD/campaign name columns have a 170px minimum width.

## 14. Contests from CareSense (added 11 Dec 2026)
- On an "Activity / Contest" announcement the Super Admin can set Contest from/to dates, measures (GMV, OB CC, CA) and Rank by. Results are computed live (no sheet needed); an uploaded results file overrides this.
- Logic is the incentive's own SQL with only the dates changed (built at runtime from SQL_CAMP and the cc CTE of SQL_BD):
  - GMV = DIY donations dated within [from, to] on the BD's Main/DIY/Medical/Non-SMA campaigns, counting OB and IB-partner campaigns only (partner list = bd_hospitals_target of the start month).
  - OB CC = the cc CTE of SQL_BD with camp_created_date within [from, to].
  - CA = counted campaigns whose lifetime raised was below ₹10,000 before `from` and at least ₹10,000 by `to` (crossed activation within the dates; threshold = Rules "Activation").
- Pool = the synced month's BDs in scope (Floater & Focus by default). Rank by the chosen measure (ties share a rank; zero gets no rank). Saved to announce/res_<id> with auto, from, to, upd.
- Recomputed when published, on every Super Admin sync while the contest is running or ended under 3 days ago, and with "Refresh results now" in the announcement drawer.
- Nov 2026 check: full-month contest gives 741 campaigns (same as the month sync), counted GMV ₹5,43,59,939 across all roster BDs, 267 CA.
- Contest qualification and prizes (11 Dec 2026): optional "Qualify only if <measure> ≥ N" and "Prizes for top places ₹" (e.g. 5000, 3000, 2000). Only qualifiers with a value > 0 on the rank measure are ranked; prize = prizes[rank−1] (ties share rank and prize). Extra columns: Qualified (…), Still needed (…), Prize ₹. Contest prizes are shown only; they are not added to the incentive payout automatically (use Spot Incentive).

## 15. Plan 8% booster end date (Vaibhav, 11 Dec 2026; a logic change he asked for)
- Rules key `boostTo` (default '2026-11'): the +0.35% Plan 8% booster and its "+0.35% booster" tag apply only when the billing month ≤ boostTo. From Dec 2026 a Plan 8% campaign earns the plain matrix rate and shows no tag. Editable in Rules & recipients ("Booster applies up to (month)"). The Rules export sheet shows "0% (booster ended after 2026-11)" for later months. Nov 2026 outputs are unchanged (verified identical); Dec drops the booster (verified on test data).

## 16. Contest prizes in the payout (Vaibhav, 11 Dec 2026; a logic change he asked for)
- Contest prizes (any results column named like "Prize") are added to the BD's **Spot incentive** for the billing month of the contest end date (uploaded results without dates: the month the announcement was posted). calc: `cp = S.cprize[bd]`, `spot = manual spot + cp`, final = max(0, gross − penalty + spot + adjustment). Like manual spot, it is paid whatever the unlock status.
- S.cprize is rebuilt from announce/res_* on month load, after a contest is published or refreshed, and saved in months/YYYY-MM as `cprize`; a locked month keeps its saved prizes.
- BD table: "Spot / adj." split into **Spot ₹** (shows "incl. contest ₹X") and **Adjustment ₹** (manual override); group rows sum each. Detail line shows Spot (with contest prize) and Adjustment separately.
- Export: new read-only column **Contest Prize Rs** after "Spot Incentive Rs" (one-pager and payout sheet). "Spot Incentive Rs" stays the manual spot only, so re-upload never double counts.
- Command Center: new KPI card **Spot incentive** (total, with "₹X contest prizes · ₹Y manual spot"); KPI row is 6 cards.

## 17. Security model (11 Dec 2026, go-live)
- db rules (declared capability): default read view / write admin; `snaps`, `months`, `config`, `annres` and `bdview` are read+write **admin** (owner/Editors only); `bdview/{self}` is read **view** for that person only. Verified with asLevel view: snaps blocked; bdview/<own id> readable; bdview/<other id> blocked.
- Super Admin = page owner or Editor only (the email list and the People "Super Admin" role were removed, because a non-Editor cannot read admin data).
- RH/CL/BD never read the full data. After every sync, edit, rule/role change, prize or contest refresh (4 s debounce, skip if unchanged), the admin page writes `bdview/<userId>` = {role, scope, label, cfg, months:{YYYY-MM:{bds, camps (CAMP_KEYS arrays), adj{bd,camp}, targets, cprize, locked, verified, synced}} (last 3 months), con:{annId: their contest rows}}. Removing a person deletes their view. Viewer pages read only that doc; calc runs on it unchanged.
- Contest results live in `annres/<id>` (admin); viewers get only their rows via their view. Announcements (`announce/list`) and media stay readable by everyone who can open the page.
- Email addresses are masked on screen (ab•••c@domain) in Rules (full value shown only while editing), People & Access, Approval & Payout, Audit and messages; real addresses are used only when sending.
- No phone/mobile/email columns are queried from CareSense. Campaign titles (may contain patient names) reach only the BD/CL/RH who owns those campaigns.
- Still cosmetic: copy blocking and the watermark. Who can open the page is set by the owner's Share settings.

## 18. Invite by email and access requests (11 Dec 2026)
- People & access has "Invite by email": email + role (RH/CL/BD) + what they see, saved in config/app lists.invites (admin only).
- Anyone who opens the page with no role writes req/<their user id> automatically (db rule req/{self}: read view, write interact; req: admin). A "Request access" button retries it.
- When a Super Admin opens the page (or the People drawer), invites are matched to requests by the requester's email; the role is copied to roles[id], the invite and request are removed, and the person's bdview is published.
- People & access also lists pending requests with Role/Sees/Add/Dismiss, for people the search cannot find.
- Limit: a person shared view-only cannot write anything, so testers must be shared at the level that allows interaction (Contributor).
- Achieved overrides: months/<m>.targets[bd] may carry ccA and gmvA (CC and GMV achieved, e.g. copied from the BD GMV dashboard); calc uses t.ccA ?? ob_cc and t.gmvA ?? campaign GMV.
- (11 Dec, Vaibhav: "keep it updated from the dashboard itself") Every Sync deletes saved ccA/gmvA overrides (unless the month is locked), so achieved CC/GMV always come from the live CareSense pull, which uses the BD GMV dashboard logic (verified identical per BD for Nov 2026).

## 19. BD portal for people without Claude (11 Dec 2026)
- Command Center "Publish to BD portal" (and an automatic update 15 s after each sync or save, unless the month is locked) writes the computed results to a private Google Sheet (lists.portalSheet = sheet ID):
  - Tab M_<month>: Month, BD ID, BD Name, CL, RH, Zone, City, and Data (JSON holding the viewer status label, CC/GMV/DMP/form-fill figures, the gross-to-final breakdown and the campaigns).
  - Tab Announcements: text only.
  - Tab Meta: published and synced times.
  - Tab Access: maintained by hand.
- Status label for viewers: Near-miss shows as Locked, Grace unlocked shows as Unlocked. Cells starting with = + - @ are prefixed with ' so they are never read as formulas.
- Portal = Google Apps Script web app (portal/Code.gs + Index.html). It runs as the owner, with access limited to the impactguru.com domain. getData filters rows server-side by the Access tab (BD = BD ID, CL = CL name, RH = RH name, Admin = all), with a 5-minute cache. No calculation happens in the portal.
