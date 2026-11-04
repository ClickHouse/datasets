-- Credit lines that name more than one artist, which is how MusicBrainz records a collaboration. The
-- join phrase is part of the data: "feat.", " & ", " vs. " all mean different things.
SELECT
    n.join_phrase AS phrase,
    count() AS credits,
    uniqExact(n.artist_credit) AS distinct_credit_lines
FROM musicbrainz_artist_credit_name AS n
WHERE notEmpty(trim(n.join_phrase))
GROUP BY phrase
ORDER BY credits DESC
LIMIT 1000;
