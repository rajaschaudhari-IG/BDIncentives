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
