-- The US broadcast landscape today, by service and status, from the FCC's live station directory.
SELECT service, service_name, status, count() AS stations
FROM fcc_broadcast_facilities
GROUP BY service, service_name, status
ORDER BY service, stations DESC;
