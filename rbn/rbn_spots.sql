-- Every callsign the Reverse Beacon Network's skimmers have decoded since February 2009.
--
-- RBN is a network of automated receivers that listen across a whole band at once, decode every CW,
-- RTTY or PSK signal they hear, and report the callsign. Where WSPR measures a designed beacon
-- path, this measures *actual operating*: one row is a real station calling CQ, and a real receiver
-- somewhere else hearing it.
--
-- The two together are the interesting part. WSPR tells you what the ionosphere could do; RBN tells
-- you what people did with it, and contest weekends are visible in the row count as step changes.
--
--     -- Who heard this station during one contest, and from which continent.
--     SELECT rx_call, any(rx_continent), count(), round(avg(snr_db)) FROM datasets.rbn_spots
--     WHERE tx_call = 'Z32TO' AND time >= '2023-11-25' AND time < '2023-11-27'
--     GROUP BY rx_call ORDER BY count() DESC
--
-- A spot is not a contact. The skimmer heard a callsign; whether anybody answered it is not in this
-- data, and the same transmission is reported independently by every skimmer that decoded it - that
-- redundancy is the point of the network, and it means `count()` is a measure of how widely a signal
-- was heard, not of how many times it was sent.
--
-- There are no coordinates and no distances here, because RBN does not publish grid squares - only
-- the DXCC prefix and continent of each end. Joining `tx_prefix` to a prefix-to-entity list is the
-- usual way to get further, and `fcc_amateur` resolves the US callsigns to a state.
ATTACH TABLE datasets.rbn_spots UUID 'c0f076f3-497a-5324-b1d4-1568a4c5b2c9'
(
    time DateTime,                              -- when the skimmer decoded it, UTC, second resolution
    -- The band as RBN labels it, a string: '40m', '20m', '472kHz'. Kept as published rather than
    -- normalised to a number, because '472kHz' and '4m' are not integers of the same unit and the
    -- label is what the network's own tooling uses.
    band LowCardinality(String),
    frequency_khz Float32,                      -- as reported, kilohertz
    tx_call String,                             -- the station that was heard
    tx_prefix LowCardinality(String),           -- its DXCC prefix, as RBN resolved it
    tx_continent LowCardinality(String),        -- AF AN AS EU NA OC SA
    rx_call LowCardinality(String),             -- the skimmer that heard it
    rx_prefix LowCardinality(String),
    rx_continent LowCardinality(String),
    -- What the skimmer thought it was hearing: CQ (calling), DX (working someone),
    -- BEACON, or 'NCDXF B' for one of the International Beacon Project transmitters.
    spot_type LowCardinality(String),
    tx_mode LowCardinality(String),             -- CW, RTTY, PSK31, PSK63, FM
    snr_db Int16,                               -- as the skimmer measured it
    speed_wpm UInt16,                           -- sending speed, words per minute; 0 for non-CW
    -- The skimmer is the other half of every question and the sort key can only serve one of them.
    INDEX rx_call_bf rx_call TYPE bloom_filter(0.01) GRANULARITY 4
)
ENGINE = MergeTree
-- A month, not a day. The load unit is a month of daily files, and a partition per day would be
-- 6,400 of them on a disk that manages a handful of object operations a second; a partition per
-- month is 213 and still lets a failed month be undone exactly with DROP PARTITION. Each daily file
-- was checked to hold only its own day, so a month's files are exactly one partition.
PARTITION BY toYYYYMM(time)
ORDER BY (band, tx_call, time)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
