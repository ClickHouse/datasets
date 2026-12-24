-- Distribution of edit sizes (bytes added or removed) on English Wikipedia.
SELECT quantilesExact(0.01, 0.1, 0.5, 0.9, 0.99)(data.length.new.:Int64 - data.length.old.:Int64) AS delta_bytes FROM wikipedia_edits WHERE time >= now() - INTERVAL 1 DAY AND data.wiki.:String = 'enwiki' AND data.type.:String = 'edit';
