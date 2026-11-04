-- Most common words in captions (a quick text-analytics example).
SELECT arrayJoin(splitByChar(' ', lower(caption))) AS word, count() AS c FROM laion_5b_100m WHERE id < 1000000 GROUP BY word HAVING length(word) > 3 ORDER BY c DESC LIMIT 1000;
