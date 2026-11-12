-- What was generated and from what. There is no download: the benchmark ships an R script with
-- `set.seed(108)` in it, so the provenance is the script's revision plus the four arguments.
SELECT name, rows, k, na_pct, sorted,
       formatReadableSize(csv_bytes) AS csv,
       substring(generator_revision, 1, 12) AS rev,
       generated_at
FROM h2o_datasets FINAL
ORDER BY k DESC, na_pct, sorted;
