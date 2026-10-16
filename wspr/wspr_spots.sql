-- Every radio path WSPR has measured since 2008: twelve billion of them.
--
-- WSPR ("whisper") is a beacon mode. A station transmits its callsign, Maidenhead grid square and
-- power in a two-minute slot at a few milliwatts to a few watts, and every receiver on that band
-- that decodes it uploads a report. One row here is one such report: *this transmitter was heard
-- by that receiver, at this instant, at this signal-to-noise ratio*, with both ends located and
-- the great-circle distance already computed.
--
-- That shape is unusual and it is the point. Almost every other propagation dataset is a model, a
-- prediction or a single station's log. This is the measured ionosphere, from both ends, every two
-- minutes, across eighteen years and two solar cycles.
--
--     -- The 20 m band over a solar cycle, as median distance per month.
--     SELECT toStartOfMonth(time) AS m, median(distance_km), count()
--     FROM datasets.wspr_spots WHERE band = 14 GROUP BY m ORDER BY m
--
-- The sort key puts one station's whole history on one band next to itself, which is the query
-- people actually arrive with ("how did my beacon do over the cycle"), and the month partition
-- means a time range never touches a file it does not need. Finding a *receiver* instead needs the
-- bloom filter; see below.
--
-- Coordinates are NOT stored, on purpose. `tx_grid` and `rx_grid` are Maidenhead locators and the
-- centre of a square is an exact function of them, so four more Float32 columns on twelve billion
-- rows would buy nothing that a WITH clause cannot compute - queries/05_grid_to_latlon.sql has the
-- expression, tested. The source's own `distance_km` and `azimuth` answer most path questions
-- without any of it.
--
-- The data is as reported, which means it is not clean. WSPRnet does no validation: a receiver
-- with a broken clock, a mistyped grid, a decode of noise and a station running WSPR on a
-- frequency that does not exist all appear here exactly as they arrived. In 2015-06 alone, 67 rows
-- claim a frequency of 10000.000000 MHz and carry a `band` of 32767 - Int16 saturation, in the
-- source. Filter before you conclude.
ATTACH TABLE datasets.wspr_spots UUID 'a91a2ef6-6834-5e8d-902d-1db0be750c2a'
(
    -- WSPRnet's own id, strictly increasing with upload order. The most expensive column in the
    -- table by some way - 1.95 bytes a row measured over 2015-06, where tx_sign costs 0.009 - so
    -- about 24 GB of the 87. Kept anyway: it is the only thing that makes a row addressable and
    -- reconcilable against the source, and gaps in it are how the archive's own losses would show.
    spot_id UInt64,
    time DateTime,                              -- start of the two-minute transmission slot, UTC
    -- Band as WSPRnet labels it: the integer megahertz of the band, with 0 for 630 m (475 kHz) and
    -- -1 for 2200 m (137 kHz). Not derived here - it is a column in the file, and keeping the
    -- source's own labelling is what lets a row be traced back to the line it came from.
    band Int16,
    -- The published MHz as integer hertz. Int64, not UInt64, because the source contains negative
    -- frequencies: nine rows of February 2026 report between -1.5 and -2.0 MHz, and every one of
    -- them is on band -1, the 2200 m allocation at 137 kHz. Somebody's software subtracted a dial
    -- frequency the wrong way round. They are nonsense and they are what the file says; storing
    -- them faithfully costs nothing, and a zero invented for them would hide the one thing that
    -- makes them findable.
    frequency_hz Int64,
    tx_sign LowCardinality(String),             -- the transmitting station
    tx_grid LowCardinality(String),             -- its Maidenhead locator, 4 or 6 characters
    rx_sign LowCardinality(String),             -- the receiving station that decoded it
    rx_grid LowCardinality(String),
    snr_db Int8,                                -- signal to noise, dB in a 2.5 kHz reference bandwidth
    power_dbm Int8,                             -- transmitter power as the station declared it
    drift_hz Int8,                              -- measured frequency drift over the transmission
    distance_km UInt16,                         -- great circle between the two grid squares
    azimuth UInt16,                             -- from transmitter to receiver, degrees
    version LowCardinality(String),             -- the reporting software, '' in the older files
    code Int8,                                  -- WSPRnet internal; 0 for nearly everything
    -- A receiver is the other half of every question here, and the sort key can only serve one of
    -- them. 12 billion rows at a 1% false positive rate is cheap next to a full scan.
    INDEX rx_sign_bf rx_sign TYPE bloom_filter(0.01) GRANULARITY 4
)
ENGINE = MergeTree
-- PARTITION BY the load unit, deliberately. A month is one file and one insert, and when an insert
-- of three billion compressed bytes dies halfway the rows it already committed have to go. The
-- parts a query id wrote can be dropped only until a merge folds them into parts written by
-- nobody, which takes minutes; DROP PARTITION is exact whatever the merges have done. Verified
-- that this is safe: every monthly file checked (2008-03, 2012-06, 2015-06, 2026-05) holds
-- timestamps from that month and no other, so a partition is exactly a file.
PARTITION BY toYYYYMM(time)
ORDER BY (band, tx_sign, time)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
