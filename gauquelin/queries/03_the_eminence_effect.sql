-- Ertel's eminence effect: the more often an athlete is cited, the more often Mars is in a key sector.
--
-- Suitbert Ertel compiled 4,384 athletes, ranked them by how many reference books name them
-- (ZITRANG, 1 to 6) and listed the sector of Mars at each birth (MARS, 1 to 36 from its rise). The
-- key sectors are 36, 1-3 and 9-12, just after rising and culminating. This was the strongest
-- argument on the Mars side. The other reading is selection: Gauquelin collected champions while
-- knowing what he hoped to find, and in this same list the 2,888 he published (QUEL starts with G:)
-- have 28% in the key sectors, the 1,496 he did not have 21%.
SELECT
    toUInt8(raw['ZITRANG']) AS eminence_rank,
    count() AS athletes,
    countIf(toUInt8(raw['MARS']) IN (36, 1, 2, 3, 9, 10, 11, 12)) AS in_key_sectors,
    round(100 * in_key_sectors / athletes, 1) AS percent,
    round(100 * sqrt(percent / 100 * (1 - percent / 100) / athletes), 1) AS standard_error
FROM gauquelin_records
WHERE source = '3a_sports'
GROUP BY eminence_rank
ORDER BY eminence_rank;
