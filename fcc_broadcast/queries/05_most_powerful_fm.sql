-- The most powerful FM transmitters on the air, as licensed in CDBS's last snapshot, with where
-- they are and who holds them today. ERP is in kilowatts; a class C FM station tops out at 100.
SELECT e.facility_id,
       d.callsign,
       d.licensee,
       d.community_city || ', ' || d.community_state AS community,
       e.station_class,
       max(greatest(ifNull(e.horiz_erp, 0), ifNull(e.vert_erp, 0))) AS erp_kw,
       max(e.haat_horiz_rc_mtr) AS haat_m,
       round(any(e.latitude), 4) AS lat,
       round(any(e.longitude), 4) AS lon
FROM fcc_broadcast_cdbs_fm_eng_data AS e
JOIN fcc_broadcast_facilities AS d ON d.facility_id = e.facility_id AND d.service = 'fm'
JOIN fcc_broadcast_cdbs_app_tracking AS t ON t.application_id = e.application_id
WHERE e.eng_record_type = 'C' AND t.app_status = 'GRANT'
GROUP BY e.facility_id, d.callsign, d.licensee, community, e.station_class
ORDER BY erp_kw DESC, haat_m DESC
LIMIT 1000;
