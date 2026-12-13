-- Edits per wiki in the last 24 hours.
SELECT data.wiki.:String AS wiki, count() AS edits FROM wikipedia_edits WHERE time >= now() - INTERVAL 1 DAY AND data.type.:String = 'edit' GROUP BY wiki ORDER BY edits DESC LIMIT 1000;
