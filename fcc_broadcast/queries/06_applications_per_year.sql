-- Four decades of broadcast applications in CDBS, by year of their last status and by kind: the
-- 2009 digital TV transition, the LPFM windows and the FM translator rush all show up.
SELECT toYear(t.app_status_date) AS year,
       a.app_service,
       count() AS applications
FROM fcc_broadcast_cdbs_application AS a
JOIN fcc_broadcast_cdbs_app_tracking AS t USING application_id
WHERE t.app_status_date BETWEEN '1980-01-01' AND '2024-01-31'
GROUP BY year, a.app_service
ORDER BY year, applications DESC;
