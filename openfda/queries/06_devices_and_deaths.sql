-- The kinds of medical devices with the most reported deaths. A report does not mean the device was at fault.
SELECT
    d.openfda.device_name AS device,
    d.openfda.device_class AS class,
    uniqExact(d.mdr_report_key) AS reports,
    uniqExactIf(d.mdr_report_key, d.mdr_report_key IN (SELECT mdr_report_key FROM openfda_device_events WHERE event_type = 'Death')) AS deaths
FROM openfda_device_event_devices AS d
WHERE device != ''
GROUP BY device, class
ORDER BY deaths DESC, reports DESC
LIMIT 1000;
