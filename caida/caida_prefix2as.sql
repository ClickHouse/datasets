-- The prefix-to-origin-AS mapping as RouteViews saw it, one snapshot a day since 2005 for IPv4
-- and since 2007 for IPv6.
--
-- This is the practical answer to "which AS announced this address on this date". It is derived
-- from the same RouteViews RIBs as datasets.bgp_ribs, but already reduced: one row per prefix,
-- with the origin resolved across all the collector's peers. Use bgp_ribs when the question is
-- about the path or the peer; use this when the question is about the address.
--
-- A prefix can have more than one origin on the same day - multi-origin AS, legitimate for anycast
-- and not legitimate when it is a hijack - and the source file writes those joined by underscores
-- or commas. 'origin' keeps the field exactly as published, 'asns' is it parsed. Both are here
-- because a count of rows where length(asns) > 1 is a real question, and so is reproducing the
-- file.
ATTACH TABLE datasets.caida_prefix2as UUID '9a6615c8-31f9-5321-b1b5-deffbe4f9fb9'
(
    prefix_ip IPv6,                             -- IPv4 prefixes as ::ffff:a.b.c.d
    prefix_length UInt8,                        -- in the prefix's own family
    snapshot_date Date,
    family UInt8,                               -- 4 or 6
    asns Array(UInt32),                         -- origin AS(es); more than one means MOAS
    origin String                               -- the field exactly as the file wrote it
)
ENGINE = MergeTree
ORDER BY (prefix_ip, prefix_length, snapshot_date)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
