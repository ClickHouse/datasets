-- Whether naming a group changes how a post scores.
--
-- `NORP` is spaCy's label for nationalities and religious or political groups, and on this
-- board it is where the ethnic and religious vocabulary lands - about a third of the
-- non-date entities. The question this answers is the aggregate one: do posts that name a
-- group read differently from posts that do not?
--
-- They do, substantially, and the gap is larger than any month-to-month or year-to-year
-- movement in query 02. Mentioning a place (`GPE`) or an organisation (`ORG`) moves the
-- number far less, so this is not simply "posts about politics are angrier".
--
-- The comparison is between groups of posts, which is what these scores can support. It is not
-- a claim about any individual post or any individual group.
SELECT label,
       count() AS posts,
       round(avg(toxicity), 4) AS mean_toxicity,
       round(100 * countIf(toxicity > 0.8) / count(), 2) AS pct_over_0_8,
       round(avg(insult), 4) AS mean_insult
FROM (
    SELECT p.toxicity AS toxicity, p.insult AS insult,
           if(has(labels, 'NORP'), 'mentions a group (NORP)',
              if(has(labels, 'GPE'), 'mentions a place (GPE)',
                 if(has(labels, 'ORG'), 'mentions an organisation (ORG)', 'none of the three'))) AS label
    FROM fourchan_pol_posts AS p
    INNER JOIN (
        SELECT no, groupUniqArray(label) AS labels FROM fourchan_pol_entities
        WHERE no % 100 = 0 GROUP BY no
    ) AS e ON p.no = e.no
    WHERE p.no % 100 = 0 AND p.toxicity IS NOT NULL
)
GROUP BY label
ORDER BY mean_toxicity DESC;
