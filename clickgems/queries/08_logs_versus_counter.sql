-- RubyGems.org's own counter against the CDN logs, for Rails, by month. Both count downloads of the same files, by different machinery; they cover 2017-06 to 2025-06 together.
SELECT month, counter, logs, round(100 * (logs - counter) / counter, 2) AS logs_minus_counter_pct
FROM (SELECT toStartOfMonth(date) AS month, sum(daily_downloads) AS counter FROM clickgems_daily_downloads
      WHERE gem = 'rails' AND date BETWEEN '2017-07-01' AND '2025-05-31' GROUP BY month) AS c
INNER JOIN (SELECT toStartOfMonth(date) AS month, sum(count) AS logs FROM clickgems_downloads_per_day
            WHERE gem = 'rails' AND date BETWEEN '2017-07-01' AND '2025-05-31' GROUP BY month) AS l USING month
ORDER BY month;
