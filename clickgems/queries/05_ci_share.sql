-- How much of a gem's traffic says it comes from CI. Bundler reports the CI it detects in its user agent; empty means it reported none.
SELECT month, ci, downloads, round(100 * downloads / sum(downloads) OVER (PARTITION BY month), 1) AS pct
FROM (
    SELECT toStartOfMonth(timestamp) AS month, if(user_agent.ci = '', 'none reported', user_agent.ci) AS ci, count() AS downloads
    FROM clickgems_downloads
    WHERE gem = 'rake' AND timestamp >= '2024-01-01'
    GROUP BY month, ci)
ORDER BY month, downloads DESC;
