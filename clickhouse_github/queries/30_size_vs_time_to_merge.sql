-- Do larger pull requests take longer to merge? Every pull request ever merged into ClickHouse/ClickHouse
-- is counted in a tile: lines added and deleted across, hours from opening to merge upwards.
--
-- Both axes are decimal logarithms: 0 is 1 line or 1 hour, 1 is 10, 2 is 100, 3 is 1000. The second
-- series is the running median, over the pull requests from half to twice the size. Bots' pull
-- requests, backports and cherry-picks are left out.
WITH merged AS
(
    SELECT
        round(log10(additions + deletions), 2) AS log10_lines,
        round(log10(dateDiff('second', created_at, merged_at) / 3600), 2) AS log10_hours
    FROM clickhouse_github_issues FINAL
    WHERE repo = 'ClickHouse/ClickHouse' AND type = 'PullRequest' AND state = 'MERGED'
        AND additions + deletions > 0 AND dateDiff('second', created_at, merged_at) > 0
        AND author NOT IN (SELECT login FROM clickhouse_github_users WHERE type = 'Bot')
        AND NOT startsWith(author, 'robot-')
        AND NOT match(title, '(?i)^(cherry.?pick|backport)')
)
SELECT log10_lines, log10_hours, 'pull request' AS series
FROM merged
UNION ALL
SELECT DISTINCT
    log10_lines,
    median(log10_hours) OVER (ORDER BY toInt32(round(log10_lines * 100)) RANGE BETWEEN 30 PRECEDING AND 30 FOLLOWING) AS log10_hours,
    'median' AS series
FROM merged
ORDER BY series DESC, log10_lines
FORMAT Chart
SETTINGS chart_type = 'heatmap', chart_x = 'log10_lines', chart_y = 'log10_hours', chart_series = 'series',
    chart_image_height = 1000, chart_grid_size = 1000;
