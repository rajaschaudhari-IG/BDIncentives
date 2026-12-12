# BD Incentives

Crowdfunding (CF) BD incentive and payout app for ImpactGuru, built on live CareSense (ClickHouse) data.
This folder is the hand-off point for a new Claude Code session: start here, then read `docs/MASTER_PROMPT.md` (full rebuild spec).

Snapshot taken 12 Dec 2026 from the live "ImpactGuru BD Incentive & Payout Command Center" artifact, version `1796989007-197f`.
The live artifact is still the source of truth for the claude.ai app; diff against it before changing or republishing anything.

## What is here

| Path | What it is |
|---|---|
| `frontend/index.html` | The whole Command Center app (single HTML file, live artifact code). Default email lists are blank (`LISTS0`); set them in Rules & Recipients. |
| `backend/` | Small Node server that runs the three fixed queries on ClickHouse (`GET /api/query/{bd,camp,rev}?month=YYYY-MM`, bearer token). Env names in `backend/.env.example`. |
| `backend/queries/*.sql` | The exact SQL the app runs (`{M}` = first day of the month). Verified identical to `SQL_BD`, `SQL_CAMP`, `SQL_REV` in `frontend/index.html`. |
| `sql/` | Same queries as standalone files, plus `gtm_revenue_nov2026.sql` (the BD GTM revenue query the user supplied). |
| `portal/` | Google Apps Script BD portal (for staff without Claude seats) fed by "Publish to BD portal". See `portal/SETUP.md`. |
| `render.yaml`, `.github/workflows/deploy-pages.yml` | Hosting scaffold: frontend on GitHub Pages, backend on Render (repo `BDIncentives`, branches `production` and `development`). |
| `docs/MASTER_PROMPT.md` | Full spec for rebuilding the app. Keep it in sync with every app change. |

No credentials are stored here. This folder may become a public repo: keep staff email addresses, ClickHouse credentials and tokens out of every file.

## Policy (CF, effective 1 Nov 2026)

Source: the "DIY + Lending Incentive Structure" Google Sheet, tabs BD, CL, RH only.

- **Rate matrix:** GMV TvA (rows) x OB CC TvA (columns), bands 75-80, 80-85, 86-90, 91-95, 96-100, 100+. Each band starts at its lower number.
- **Unlock gates:** OB CC TvA >= 80% and overall GMV (OB + IB) TvA >= 80%. The campaign (DIY) part also needs DMP verified TvA >= 70%.
- **Near-miss 75-79.9%:** stays at Rs 0; only the Super Admin sees it and can grant a grace unlock with a reason.
- **Per campaign:** GMV this month x (matrix rate + 0.35% if Plan 8%), capped at Rs 20,000 per slug per month (cap resets monthly).
  The Plan 8% +0.35% booster applies only up to Nov 2026 (`boostTo='2026-11'`); from Dec 2026 no booster and no booster tag.
- **Eligible campaigns:** OB partner, OB non-partner and IB partner campaigns, activated (lifetime raised >= Rs 10,000). CPN, inside-sales and IB non-partner campaigns are excluded.
- **Add-ons:** Accelerate Rs 2,000 per eligible lead (shoot date in month), C2C 2% of incremental revenue (manual input).
- **Form fill:** below 75% deducts 10% of gross. Denominator = BD's OB campaigns created in the month that raised > Rs 17,500 by month end; numerator = those with Initial Attachment Part B (insurances module_type 30, status 1) with OTP declaration verified, both within the month (Settings toggle `ffMonth`).
- **Final** = gross - penalty + spot (incl. contest prizes) +/- manual adjustment, never below 0.
- **Guardrail:** total incentive should stay at or below 1% of revenue (which revenue basis, all roster BDs or floater only, is still open).
- Other caps per policy: CL Rs 15k, RH Rs 10k per slug; CL/RH payouts are not calculated yet.

## Data rules (agreed with the user)

- Live CareSense data only. No dummy data.
- Every number must match the CareSense dashboards exactly (BD GMV and BD GTM drill-down logic), with no reinterpretation; only dates change.
- Roster, hierarchy and targets: `impactguru.bd_employee_history`. Actuals credited to `master_campaigns.bdm_id`.
- Partner hospital = any row in `bd_hospitals_target` for the month.
- Revenue = tip + CP (/1.18) + FRC + FRC upsells, full calendar month, mapped to roster BDs only (unassigned excluded). SMA rule = disease list or the listed pusher names. CPN BDs are excluded by id list (in `rev.sql`).
- Nov 2026 reconciliation: every payout metric in the app matched CareSense definitions per BD; floater total GMV 4,39,53,100.

## App rules

- Roles: Super Admin, RH, CL, BD. Each RH/CL/BD reads only their own slice (`bdview/<id>` db rule).
- Every incentive change is logged with the BD's final before, after and gap (audit only, never changes payout math). An automatic change-report email with an Excel attachment goes to the report list; approval and payout emails need a confirm click.
- Contests are KRA-based (GMV, CC, CA) over any date range, using the incentive SQL with only the dates changed; prizes become Spot incentive in the contest's end month.
- UI changes are UI-only: never change formulas, thresholds, rounding, import/export or data. Back up first and run a before/after regression of every payout output on the same inputs.
- Must work well on phones.

## Open questions

- Which revenue figure the 1% guardrail uses.
- Contest CA definition (crossed Rs 10k within the dates, or CareSense `new_perf_date`).
- C2C baseline; CL and RH payout calculation.

## Next: lending team

Once CF is approved, the same build is to be replicated for the lending team, whose policy (the Lending tab) and calculations differ.
