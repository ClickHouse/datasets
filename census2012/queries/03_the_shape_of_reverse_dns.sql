-- Who owned the named part of the address space. Most of IPv4 has no PTR record at all - error 3,
-- notexist, is the single most common result in the census - so this is the minority that did, cut
-- by the last two labels of the name.
SELECT
    arrayStringConcat(arraySlice(splitByChar('.', name), -2), '.') AS domain,
    count() AS addresses
FROM census2012_rdns
WHERE name != ''
GROUP BY domain
ORDER BY addresses DESC
LIMIT 1000;
