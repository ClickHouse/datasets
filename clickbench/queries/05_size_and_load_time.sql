-- How much space the same 100 million rows take in each system, and how long they take to load.
--
-- The newest result on c6a.4xlarge. A load time of 0 means the system reads the files in place.
SELECT
    system,
    file_date,
    formatReadableSize(data_size) AS size,
    round(load_time) AS load_seconds
FROM
(
    SELECT *
    FROM clickbench_results
    WHERE name = 'c6a.4xlarge.json' AND NOT has(tags, 'historical')
    ORDER BY file_date DESC
    LIMIT 1 BY directory
)
WHERE error = '' AND data_size > 0
ORDER BY data_size, system
LIMIT 1000;
