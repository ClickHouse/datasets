-- Benchmark query 2: aggregation by IP prefix.
SELECT substring(sourceIP, 1, 8) AS prefix, sum(adRevenue) FROM amplab_uservisits_1node GROUP BY prefix;
