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
