-- The built-in measurements: ping, traceroute and DNS against the root servers, running
-- continuously since 2010. These are the ids worth fetching results for.
SELECT msm_id, type, af, dst_name, interval_seconds, participant_count, start_time
FROM atlas_measurements
WHERE snapshot_date = (SELECT max(snapshot_date) FROM atlas_measurements)
  AND msm_id < 10000 AND status_name = 'Ongoing'
ORDER BY msm_id;
