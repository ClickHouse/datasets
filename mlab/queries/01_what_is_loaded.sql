-- Coverage by scope.
SELECT scope, uniqExact(scope_id) AS entities, count() AS objects,
       min(year) AS first_year, max(year) AS last_year,
       formatReadableQuantity(sum(rows_loaded)) AS rows
FROM mlab_files FINAL GROUP BY scope ORDER BY scope;
