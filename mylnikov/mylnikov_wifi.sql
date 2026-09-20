-- Wi-Fi access points seen at a known position: a BSSID and where it was observed. This is how a
-- device without GPS works out where it is - it lists the networks it can hear and asks a database
-- like this one.
ATTACH TABLE datasets.mylnikov_wifi UUID '0f1dab4b-5cc3-5efc-889f-7b4537f11a43'
(
    mercator_x UInt32 MATERIALIZED 0xFFFFFFFF * ((lon + 180) / 360),
    mercator_y UInt32 MATERIALIZED 0xFFFFFFFF * (1/2 - log(tan((least(greatest(lat, -85.0511), 85.0511) + 90) / 360 * pi())) / 2 / pi()),
    INDEX idx_x (mercator_x) TYPE minmax,
    INDEX idx_y (mercator_y) TYPE minmax,
    id UInt64,                       -- the row id of the upstream database
    bssid String,                    -- the access point's MAC, twelve hex digits, no separators
    lat Float64,
    lon Float64,
    updated DateTime,                -- when the upstream record last changed
    data UInt8                       -- upstream's own source marker; 0 throughout the 2019 dump
)
ENGINE = MergeTree
ORDER BY bssid
SETTINGS disk = 'datasets', min_bytes_for_wide_part = '1Gi';
