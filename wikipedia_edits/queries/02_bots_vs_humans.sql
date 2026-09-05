-- Share of bot edits per hour.
SELECT toStartOfHour(time) AS hour, count() AS edits, round(countIf(data.bot.:Bool) / edits * 100, 1) AS bot_percent FROM wikipedia_edits WHERE time >= now() - INTERVAL 1 DAY AND data.type.:String = 'edit' GROUP BY hour ORDER BY hour;
