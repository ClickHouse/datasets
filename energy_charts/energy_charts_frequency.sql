-- The mains frequency of continental Europe, once a second, since May 2022.
--
-- One synchronous machine the size of a continent: every generator from Portugal to Poland turns
-- in lockstep, and the frequency is the tachometer. 50 Hz exactly means generation equals demand
-- at this instant. Below means demand is winning and the spinning mass of the grid is giving up
-- rotational energy to make up the difference; above means the opposite.
--
--     -- The hourly heartbeat: frequency jumps on the hour, when market schedules step.
--     SELECT toSecond(time) AS s, round(avg(hz), 4) AS mean_hz
--     FROM datasets.energy_charts_frequency
--     WHERE toMinute(time) = 0 AND time >= '2025-01-01'
--     GROUP BY s ORDER BY s
--
-- ONE SENSOR, NOT A NETWORK. This is measured at Fraunhofer ISE in Freiburg, Germany. Because the
-- synchronous area is rigidly coupled, a measurement anywhere in it is a measurement of all of it
-- to within a few millihertz - which is why one sensor is enough and why there is no location
-- column. During a split, which is the interesting case, it is a measurement of Freiburg's half.
--
-- WHY A SECOND MATTERS. The deterministic-frequency-deviation story - the sawtooth that appears
-- at every quarter-hour as market schedules step and generators ramp - is invisible at minute
-- resolution and obvious at one second. So is the inertia question: how steeply frequency falls
-- in the first seconds after a unit trips is the measurement of how much spinning mass is left on
-- a grid being rebuilt out of inverters.
ATTACH TABLE datasets.energy_charts_frequency UUID '8c157cbb-11fd-5987-aadf-18c958373f80'
(
    -- One row a second, strictly ascending, so the delta is almost always 1 and DoubleDelta stores
    -- the column in a handful of bits per row.
    time DateTime CODEC(DoubleDelta, ZSTD(1)),
    -- Four decimal places, always within a few hundred millihertz of 50. Gorilla was designed for
    -- exactly this: a float that barely moves between consecutive samples.
    hz Float32 CODEC(Gorilla, ZSTD(1))
)
ENGINE = MergeTree
-- No PARTITION BY. Every partition is a separate set of objects to create, merge and delete on a
-- disk that manages a few object operations a second, and parts never merge across a partition
-- boundary - so the column that would have been the partition key goes at the front of the sort
-- key instead, where it prunes just as well and costs nothing.
PARTITION BY tuple()
ORDER BY time
SETTINGS disk = 'energy_charts', refresh_parts_interval = 3600;
