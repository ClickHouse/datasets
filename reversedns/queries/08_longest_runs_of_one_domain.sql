-- Contiguous stretches of address space under a single registrable domain - the blocks that show
-- up on the map as large flat rectangles of one colour.
--
-- The trick is the classic gaps-and-islands one: numbering the rows per organisation and
-- subtracting that from the address gives a value constant within a run of consecutive addresses,
-- so grouping by it collapses each run to a row. Restricted to one /8 to keep it cheap; drop the
-- WHERE to do it over the whole Internet.
SELECT org,
       IPv4NumToString(min(num)) AS first_ip,
       IPv4NumToString(max(num)) AS last_ip,
       count() AS addresses
FROM (
    SELECT cutToFirstSignificantSubdomain(domain) AS org,
           toUInt32(ip) AS num,
           num - row_number() OVER (PARTITION BY org ORDER BY num) AS run
    FROM reversedns
    WHERE status = 0 AND domain != ''
      AND ip BETWEEN toIPv4('104.0.0.0') AND toIPv4('104.255.255.255')
)
GROUP BY org, run
ORDER BY addresses DESC
LIMIT 1000;
