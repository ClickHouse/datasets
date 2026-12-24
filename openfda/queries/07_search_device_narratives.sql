-- Full-text search in the narratives of device reports: batteries that caught fire.
SELECT t.mdr_report_key, e.date_received, e.event_type, t.text
FROM openfda_device_event_texts AS t
INNER JOIN openfda_device_events AS e ON e.mdr_report_key = t.mdr_report_key
WHERE hasAllTokens(t.text, ['battery', 'caught', 'fire'])
ORDER BY e.date_received DESC, t.mdr_report_key
LIMIT 1000;
