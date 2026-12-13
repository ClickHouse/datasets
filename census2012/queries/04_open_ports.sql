-- Which ports were open, across every address the SYN scan reached. A syncscan row carries the set
-- of ports that behaved the same way, so the ports have to be unrolled before they can be counted.
SELECT
    arrayJoin(ports) AS port,
    count() AS times_open
FROM census2012_syncscan
WHERE state = 'open'
GROUP BY port
ORDER BY times_open DESC
LIMIT 1000;
