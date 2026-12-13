-- Which programmes said "black swan" most, with a link to each one in the Internet Archive's TV News Archive
SELECT g.station, g.show_start, any(g.show) AS show, sum(g.count) AS c,
    concat('https://archive.org/details/', any(s.identifier)) AS archive_url
FROM datasets.gdelt_tv_ngrams AS g
LEFT JOIN datasets.gdelt_tv_shows AS s ON s.station = g.station AND s.show_start = g.show_start
WHERE g.n = 2 AND g.ngram = 'black swan'
GROUP BY g.station, g.show_start
ORDER BY c DESC
LIMIT 1000;
