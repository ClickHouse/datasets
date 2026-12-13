-- Most edited English Wikipedia pages today.
SELECT data.title.:String AS title, count() AS edits, uniq(data.user.:String) AS editors FROM wikipedia_edits WHERE time >= today() AND data.wiki.:String = 'enwiki' AND data.type.:String = 'edit' AND data.namespace.:Int64 = 0 GROUP BY title ORDER BY edits DESC LIMIT 1000;
