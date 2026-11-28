-- One artist on KEXP over the years: plays, live sessions, and the DJs who played them most
-- Death Cab for Cutie are from Bellingham, two hours north, and KEXP has played them since their
-- first cassette. The join to kexp_shows gives the hosts of each play's show.
SELECT toYear(p.airdate) AS year,
       count() AS plays,
       countIf(p.is_live) AS live,
       uniqExact(p.song) AS songs,
       topK(3)(arrayStringConcat(s.host_names, ' & ')) AS top_hosts
FROM kexp_plays AS p FINAL
LEFT JOIN kexp_shows AS s ON s.id = p.show_id
WHERE p.artist = 'Death Cab for Cutie'
GROUP BY year
ORDER BY year;
