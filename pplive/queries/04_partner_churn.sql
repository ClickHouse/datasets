-- How fast a peer's neighbourhood changes: between one answer and the next from the same peer in
-- the same probe sequence, the share of partners that stayed.
SELECT
    response,
    count() AS pairs,
    round(avg(length(arrayIntersect(partners, previous)) / greatest(length(previous), 1)), 3) AS share_kept
FROM
(
    SELECT
        response,
        partners,
        lagInFrame(partners) OVER (PARTITION BY channel, hour, minute, crawler, peer ORDER BY response
                                   ROWS BETWEEN 1 PRECEDING AND CURRENT ROW) AS previous
    FROM pplive_partners
)
WHERE response > 1
GROUP BY response
ORDER BY response;
