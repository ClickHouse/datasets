-- Benchmark query 1: scan with a filter.
SELECT pageURL, pageRank FROM amplab_rankings_1node WHERE pageRank > 1000;
