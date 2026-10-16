-- DB-IP's free IP-to-ASN database, one snapshot a month.
--
-- Kept alongside iptoasn because the two are built differently and disagree, and a disagreement
-- between two independent mappings of the same address is worth being able to see. DB-IP keeps
-- only the current and previous month on its download server, so like the others this table has
-- no history before the day it was first loaded.
ATTACH TABLE datasets.ip2asn_dbip UUID 'd6f0ed76-958c-58f6-a1d4-70a290b3a34f'
(
    range_start IPv6,
    range_end IPv6,
    snapshot_month Date,                        -- first day of the month the file is named for
    asn UInt32,
    name String
)
ENGINE = MergeTree
ORDER BY (range_start, snapshot_month)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
