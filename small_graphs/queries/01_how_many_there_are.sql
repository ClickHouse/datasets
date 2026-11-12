-- How many graphs there are on n vertices, and how fast that stops being tractable.
--
-- The table holds every graph up to eleven vertices. The counts for twelve and beyond come from
-- McKay's census, which was computed rather than enumerated - nobody has ever written down the
-- 165 billion graphs on twelve vertices, and nobody is going to write down the 10^99 on thirty.
SELECT n,
       all_graphs,
       connected,
       length(all_graphs) AS digits,
       if(n <= 11, 'enumerated here', 'counted only') AS status
FROM small_graph_counts
WHERE edges IS NULL
ORDER BY n;
