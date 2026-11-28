-- Where US aircraft went when they left the register, decade by decade. Cancellation by export
-- records the destination, so the deregistration file is a long record of the second-hand
-- aircraft trade: Canada and Mexico throughout, and lately the markets of Latin America, the Gulf
-- and Asia.
SELECT
    decade,
    sum(n) AS exported,
    arrayStringConcat(arrayMap(x -> concat(x.1, ' ', toString(x.2)),
        arraySlice(arraySort(x -> -x.2, groupArray((export_country, n))), 1, 6)), ', ') AS top_destinations
FROM
(
    SELECT intDiv(toYear(cancel_date), 10) * 10 AS decade, export_country, count() AS n
    FROM faa_deregistered
    WHERE export_country != '' AND cancel_date IS NOT NULL
    GROUP BY ALL
)
GROUP BY decade
ORDER BY decade;
