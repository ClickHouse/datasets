-- Stations that have changed call sign the most, from CDBS's call sign history: every call each
-- facility has had, oldest first; the last is the call it held in January 2024.
SELECT h.facility_id,
       any(f.fac_service) AS service,
       any(f.comm_city) || ', ' || any(f.comm_state) AS community,
       count() AS call_signs,
       arrayStringConcat(arrayMap(x -> x.2, arraySort(groupArray((h.callsign_seq_id, h.callsign)))), ' -> ') AS history
FROM fcc_broadcast_cdbs_call_sign_history AS h
LEFT JOIN fcc_broadcast_cdbs_facility AS f USING facility_id
GROUP BY h.facility_id
ORDER BY call_signs DESC
LIMIT 1000;
