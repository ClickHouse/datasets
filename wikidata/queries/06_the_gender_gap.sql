-- The share of biographies of women, by the subject's century of birth.
--
-- One of the most-cited numbers about Wikimedia, computed from the source rather than quoted.
-- Join humans (`P31 = Q5`) to their sex or gender (`P21`) and their date of birth (`P569`), and
-- the ratio climbs steadily from almost nothing in antiquity to something near a third for
-- people born after 1950 - still short of half, and that gap is the thing people argue about.
--
-- `Q6581072` is female and `Q6581097` is male; `P21` also records non-binary values, which are
-- counted in `other` and are a few thousand rows.
SELECT intDiv(toInt32(substring(b.value, 2, 4)), 100) + 1 AS century,
       count() AS people,
       countIf(g.value = 'Q6581072') AS women,
       countIf(g.value = 'Q6581097') AS men,
       count() - countIf(g.value IN ('Q6581072', 'Q6581097')) AS other,
       round(100 * countIf(g.value = 'Q6581072')
             / countIf(g.value IN ('Q6581072', 'Q6581097')), 1) AS pct_women
FROM (SELECT entity, value FROM wikidata_claims
      WHERE property = 'P569' AND snaktype = 'value' AND rank != 'deprecated'
        AND time_precision >= 9 AND value > '+1000') AS b
INNER JOIN (SELECT entity, any(value) AS value FROM wikidata_claims
            WHERE property = 'P21' AND snaktype = 'value' AND rank != 'deprecated'
            GROUP BY entity) AS g ON b.entity = g.entity
GROUP BY century
HAVING people > 1000
ORDER BY century;
