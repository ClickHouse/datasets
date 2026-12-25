-- Full-text search in the narratives of device reports: which devices have batteries that caught fire. The index
-- alone finds the reports, so this does not read the texts; add `text` to the inner query to read them.
SELECT
    d.generic_name,
    uniqExact(e.mdr_report_key) AS reports,
    uniqExactIf(e.mdr_report_key, e.event_type = 'Injury') AS injuries,
    uniqExactIf(e.mdr_report_key, e.event_type = 'Death') AS deaths,
    max(e.date_received) AS last_report
FROM openfda_device_events AS e
INNER JOIN openfda_device_event_devices AS d ON d.mdr_report_key = e.mdr_report_key
WHERE e.mdr_report_key IN (
    SELECT mdr_report_key FROM openfda_device_event_texts WHERE hasAllTokens(text, ['battery', 'caught', 'fire']))
  AND d.mdr_report_key IN (
    SELECT mdr_report_key FROM openfda_device_event_texts WHERE hasAllTokens(text, ['battery', 'caught', 'fire']))
GROUP BY d.generic_name
ORDER BY reports DESC, d.generic_name
LIMIT 1000;
