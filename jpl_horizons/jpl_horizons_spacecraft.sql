-- The spacecraft JPL Horizons holds a trajectory for: 276 of them, from Mariner 2 in 1962 to the
-- missions still cruising. One row per spacecraft, with the window Horizons will answer for.
--
-- The window is the point of this table. Horizons computes an ephemeris on demand but only inside
-- the span its navigation team has reconstructed or predicted, and asking outside it is an error
-- rather than an extrapolation. Anything reading jpl_horizons_vectors should check here first.
ATTACH TABLE datasets.jpl_horizons_spacecraft UUID '5886399d-981e-5777-8d8f-bf251cf97a38'
(
    spkid Int32,                      -- Horizons id; spacecraft are negative, -31 is Voyager 1
    name String,
    ephem_start DateTime64(3),        -- first and last instant Horizons will answer for (TDB)
    ephem_stop DateTime64(3),
    retrieved_at DateTime
)
ENGINE = ReplacingMergeTree(retrieved_at)
ORDER BY spkid
SETTINGS disk = 'datasets', min_bytes_for_wide_part = '1Gi', refresh_parts_interval = 3600;
