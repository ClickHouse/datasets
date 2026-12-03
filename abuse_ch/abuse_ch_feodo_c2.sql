-- Botnet command-and-control servers tracked by abuse.ch's Feodo Tracker: one row per server
-- (address and port) the tracker has seen, with the malware family it served and when it was
-- last seen online. The "aggressive" list, which keeps servers long offline; the standard
-- blocklist is the few that are online now.
--
--     SELECT malware, toYear(first_seen) AS year, count() AS servers
--     FROM datasets.abuse_ch_feodo_c2 GROUP BY malware, year ORDER BY year, servers DESC
--
-- The list has not changed since 2026-03-04 (its own "Last updated" line); only 104 of its
-- servers were first seen after 2023.
--
-- abuse.ch Feodo Tracker, CC0 1.0.
ATTACH TABLE datasets.abuse_ch_feodo_c2 UUID '86bc2ea1-5081-5fd7-bb47-e279504fe0e1'
(
    first_seen DateTime COMMENT 'When the tracker first saw the server, UTC',
    ip IPv4 COMMENT 'Address of the command-and-control server',
    port UInt16,
    status LowCardinality(String) COMMENT 'online or offline at the time of the list',
    last_online Nullable(Date) COMMENT 'Last day the server answered; NULL if never confirmed online',
    malware LowCardinality(String) COMMENT 'Malware family: Dridex, Emotet, QakBot, BazarLoader, ...'
)
ENGINE = MergeTree
ORDER BY (malware, ip, port, first_seen)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
