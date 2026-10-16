-- Every time a probe connected to or disconnected from the Atlas infrastructure.
--
-- This is the raw signal behind "is the internet up in this place". A disconnect is a probe losing
-- its path to RIPE's controllers, and a lot of disconnects sharing an ASN and a minute is an
-- outage - which is exactly how internet outage detection works in practice.
--
-- The source keeps only about thirty days, so this table accumulates from the day it was first
-- loaded and cannot be backfilled past that. Every hour not captured is gone.
ATTACH TABLE datasets.atlas_connections UUID '4742f86b-db23-59dc-9c3e-6924c2dc3831'
(
    timestamp DateTime,
    prb_id UInt32,
    event Enum8('connect' = 1, 'disconnect' = 2),
    asn Nullable(UInt32),                       -- null when the controller did not resolve one
    prefix String,
    controller LowCardinality(String),          -- which of RIPE's controllers the probe reached
    msm_id UInt32
)
ENGINE = MergeTree
ORDER BY (timestamp, prb_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
