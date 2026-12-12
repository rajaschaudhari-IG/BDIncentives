-- BD GTM drill-down revenue, November 2026 (your query, run as-is).
-- Only changes: dates set to 1-30 Nov 2026, impactguru. prefix on tables,
-- SETTINGS block dropped (the connector does not accept it), plus one extra
-- column (floater_rev) at the end. Result: total_revenue = 7,442,151 (with new excluded list).
WITH
    toDate('2026-11-01') AS startdate,
    toDate('2026-12-01') AS enddate,
cdr_dates AS (
    SELECT DISTINCT toDate(date) AS revenue_date
    FROM impactguru.impactguru_live_db_campaign_daily_revenues FINAL
    WHERE toDate(date) >= startdate AND toDate(date) < enddate
),
all_rates AS (
    SELECT toDate(created) AS rate_date, USD
    FROM impactguru.impactguru_live_db_currency_rate FINAL
),
rate_lookup AS (
    SELECT d.revenue_date, argMax(r.USD, r.rate_date) AS USD_rate
    FROM cdr_dates AS d CROSS JOIN all_rates AS r
    WHERE r.rate_date <= d.revenue_date
    GROUP BY d.revenue_date
),
tip_cp_agg AS (
    SELECT dmt.field_id AS cid, toDate(dmt.created_date) AS d_date,
           toFloat64(sum(dmt.impact_amount) / 1.18) AS tip,
           toFloat64(sum(dmt.cp_amount) / 1.18) AS cp
    FROM (SELECT * FROM impactguru.master_donations FINAL) AS dmt
    LEFT JOIN (SELECT * FROM impactguru.master_campaigns FINAL) AS cmt ON toUInt64(dmt.field_id) = toUInt64(cmt.id)
    LEFT JOIN (SELECT * FROM impactguru.impactguru_live_db_campaigns FINAL) AS c ON toUInt64(dmt.field_id) = toUInt64(c.id)
    WHERE toDate(dmt.created_date) >= startdate AND toDate(dmt.created_date) < enddate
      AND dmt.status <> -1 AND dmt.payment_status = 1 AND dmt.parent_donation_id = 0
      AND dmt.donation_type IN (1, 6, 7, 9)
      AND cmt.campaign_type = 'Main' AND cmt.diy_dmp = 'DIY' AND cmt.slug_title <> 'help-igf-csr'
      AND c.role_id = 0
    GROUP BY 1, 2
),
frc_agg AS (
    SELECT cdr.campaign_id AS campaign_id, toDate(assumeNotNull(cdr.date)) AS rev_date,
           toFloat64(sum(cdr.total_pg_inr + cdr.total_ig_inr + cdr.total_ig_premium_inr + cdr.total_subvention_inr + cdr.total_discount_inr)) AS rev_inr,
           toFloat64(sum(cdr.total_pg_usd + cdr.total_ig_usd + cdr.total_ig_premium_usd + cdr.total_subvention_usd + cdr.total_discount_usd) * ifNull(any(rl.USD_rate), 91.5)) AS rev_usd
    FROM (SELECT * FROM impactguru.impactguru_live_db_campaign_daily_revenues FINAL) AS cdr
    LEFT JOIN (SELECT * FROM impactguru.master_campaigns FINAL) AS cmt ON toUInt64(cdr.campaign_id) = toUInt64(cmt.id)
    LEFT JOIN rate_lookup AS rl ON toDate(assumeNotNull(cdr.date)) = rl.revenue_date
    WHERE cdr.date IS NOT NULL
      AND toDate(assumeNotNull(cdr.date)) >= startdate AND toDate(assumeNotNull(cdr.date)) < enddate
      AND cdr.status = '1' AND cmt.diy_dmp = 'DIY' AND cmt.slug_title != 'help-sma-1'
    GROUP BY 1, 2
),
frc_upsell_agg AS (
    SELECT cmt.id AS cid, toDate(cf.approved_at) AS approved_date,
           toFloat64(multiIf(
               (toString(cf.currency_type) IN ('2', 'USD')) AND cf.sign = 1,  toFloat64(cf.amount) * ifNull(rl.USD_rate, 91.5),
               (toString(cf.currency_type) IN ('2', 'USD')) AND cf.sign = -1, toFloat64(cf.amount) * ifNull(rl.USD_rate, 91.5) * -1,
               toFloat64(cf.amount) * cf.sign)) AS Amount
    FROM (SELECT * FROM impactguru.impactguru_live_db_campaign_fees FINAL) cf
    LEFT JOIN (SELECT * FROM impactguru.master_campaigns FINAL) cmt ON toUInt64(cmt.id) = toUInt64(cf.campaign_id)
    LEFT JOIN rate_lookup AS rl ON toDate(cf.approved_at) = rl.revenue_date
    WHERE cf.status = 1 AND cf.name = 'FRC' AND cmt.diy_dmp = 'DIY'
      AND toDate(cf.approved_at) >= startdate AND toDate(cf.approved_at) < enddate
),
revenue_org_partner AS (
    SELECT cmt.id AS ccid,
           CASE WHEN cmt.partner_id IS NULL OR cmt.partner_id = 0 THEN cmt.hospital_id ELSE cmt.partner_id END AS pid,
           CASE WHEN pid IN (SELECT partner_id_dup FROM impactguru.org_partner_id_mapping) THEN pm.partner_id_org ELSE pid END AS org_pid
    FROM (SELECT * FROM impactguru.master_campaigns FINAL) cmt
    LEFT JOIN (SELECT * FROM impactguru.org_partner_id_mapping) pm ON pid = pm.partner_id_dup
),
combined_activity AS (
    SELECT cid, activity_date, sum(tip) AS tip, sum(cp) AS cp, sum(rev_inr) AS inr_rev, sum(rev_usd) AS usd_rev,
           sum(rev_inr + rev_usd) AS frc, sum(frc_upsell_amount) AS frc_upsell_amount
    FROM (
        SELECT toInt64(cid) AS cid, d_date AS activity_date, tip, cp, 0.0 AS rev_inr, 0.0 AS rev_usd, 0.0 AS frc_upsell_amount FROM tip_cp_agg
        UNION ALL
        SELECT toInt64(campaign_id) AS cid, rev_date AS activity_date, 0.0 AS tip, 0.0 AS cp, rev_inr, rev_usd, 0.0 AS frc_upsell_amount FROM frc_agg
        UNION ALL
        SELECT toInt64(cid) AS cid, approved_date AS activity_date, 0.0 AS tip, 0.0 AS cp, 0.0 AS rev_inr, 0.0 AS rev_usd, Amount AS frc_upsell_amount FROM frc_upsell_agg
    )
    GROUP BY cid, activity_date
),
revenue_p_team AS (
    SELECT ca.cid AS camp_id, ca.activity_date AS dd_date, ca.tip, ca.cp, ca.inr_rev AS rev_inr, ca.usd_rev AS rev_usd,
           ca.frc, ca.frc_upsell_amount,
           CASE WHEN lower(cmt.team) LIKE '%outbound%' THEN 'Outbound'
                WHEN lower(cmt.team) LIKE '%inside%' THEN 'Inside' ELSE 'Inbound' END AS IB_OB,
           CASE WHEN bht.type = '' THEN 'Non Partner'
                WHEN bht.type = 'Partner Floater' THEN 'Partner Floater' ELSE 'Partner' END AS P_NP,
           multiIf(
               lower(cmt.disease) IN ('sma type ii','spinal muscular atrophy','sma','sma type two','sma type one','sma type three',
                                      'sma ii','sma type 2','spinal muscular atrophy type 1','sma type 1','spinal muscular dystrophy')
               OR lower(cmt.disease) LIKE '%spinal muscular atrophy sma%'
               OR lower(cmt.disease) LIKE '%sma - spinal muscular atrophy%'
               OR lower(cmt.pusher_1_name) IN ('divya singh','shijin alex','minal beligeri','deepak singh','nishita kumbhare'),
               'SMA', 'Non-SMA') AS is_sma,
           cmt.bdm_id AS bd_id
    FROM combined_activity AS ca
    INNER JOIN (SELECT * FROM impactguru.master_campaigns FINAL) AS cmt ON toInt64(ca.cid) = toInt64(cmt.id)
    LEFT JOIN revenue_org_partner AS op ON toInt64(cmt.id) = toInt64(op.ccid)
    LEFT JOIN (SELECT * FROM impactguru.bd_hospitals_target) AS bht
        ON toInt64OrNull(toString(op.org_pid)) = toInt64OrNull(toString(bht.partner_id))
       AND toStartOfMonth(ca.activity_date) = toStartOfMonth(bht.year_month)
),
revenue_final AS (
    SELECT pt.dd_date AS activity_date, pt.tip, pt.cp, pt.rev_inr, pt.rev_usd, pt.frc, pt.frc_upsell_amount, pt.bd_id
    FROM revenue_p_team AS pt
    WHERE concat(pt.P_NP, ' - ', pt.IB_OB) IN ('Partner - Outbound','Non Partner - Outbound','Partner Floater - Outbound','Partner Floater - Inbound','Partner - Inbound')
      AND pt.is_sma = 'Non-SMA'
      AND pt.bd_id NOT IN (6118397,5778852,199694,6235577,6583898,6197634,6965829,7840724,6599347)
)
SELECT
    round(sum(tip)) AS total_tip,                                   -- 616,636
    round(sum(cp)) AS total_cp,                                     -- 1,548,225
    round(sum(frc)) AS total_frc,                                   -- 4,148,060
    round(sum(frc_upsell_amount)) AS total_frc_upsell,              -- 1,794,792
    round(sum(tip + cp + frc + frc_upsell_amount)) AS total_revenue, -- 7,442,151 (with new excluded list)
    round(sumIf(tip + cp + frc + frc_upsell_amount,
        toInt64OrZero(toString(bd_id)) IN (SELECT toInt64(bd_id) FROM impactguru.bd_employee_history
                                           WHERE year_month = startdate AND focus_floater IN ('Floater','Focus')))) AS floater_rev  -- 5,732,439
FROM revenue_final
