-- Round-trip time under load, by continent: the number that decides whether the internet feels
-- fast, as opposed to the number that decides whether it is fast.
SELECT toStartOfQuarter(date) AS quarter, scope_id AS continent,
       round(avg(dl_rtt), 1) AS download_minrtt_ms,
       round(avg(ul_rtt), 1) AS upload_minrtt_ms
FROM (SELECT date, scope_id, any(download_minRTT_MED) AS dl_rtt, any(upload_minRTT_MED) AS ul_rtt
      FROM mlab_daily_stats WHERE scope = 'continent' GROUP BY date, scope_id)
GROUP BY quarter, continent ORDER BY quarter, continent;
