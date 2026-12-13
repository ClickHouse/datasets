-- How many of the 124 million entities have a label in each language, and how much of that is
-- a person's work rather than a bot's.
--
-- English leads, but not by as much as expected, and the shape below it is not a ranking of
-- speakers. A language jumps the list when somebody writes a bot: Dutch, Swedish, Cebuano and
-- Egyptian Arabic all sit far above their editor counts because an import gave millions of
-- items a label at once.
--
-- The `descriptions` column is the giveaway. A language with many more descriptions than labels
-- is one where a template wrote "scientific article published in 2020" into every bibliographic
-- item; a language with more labels than descriptions was filled in by hand.
SELECT language,
       countIf(kind = 'label') AS labels,
       countIf(kind = 'description') AS descriptions,
       countIf(kind = 'alias') AS aliases,
       round(countIf(kind = 'description') / countIf(kind = 'label'), 1) AS desc_per_label
FROM wikidata_terms
GROUP BY language
ORDER BY labels DESC
LIMIT 1000;
