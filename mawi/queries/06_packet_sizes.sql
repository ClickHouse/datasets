-- The bimodal shape every packet trace has: tiny acknowledgements and full-MTU data, and very
-- little in between.
SELECT size_min, size_max, formatReadableQuantity(sum(packets)) AS total_packets,
       round(100 * sum(packets) / sum(sum(packets)) OVER (), 2) AS pct
FROM mawi_packet_sizes GROUP BY size_min, size_max ORDER BY size_min;
