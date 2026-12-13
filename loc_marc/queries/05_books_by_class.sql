-- Books per Library of Congress class, with the class's caption from the classification schedule.
--
-- The call number's letters are the class: QA is mathematics, PS American literature. The caption
-- comes from loc_marc_classification, where the top of each schedule is the span with no captions
-- above it: QA1-QA939, Mathematics.
WITH regexpExtract(lc_call_number, '^([A-Z]{1,3})[0-9]', 1) AS letters
SELECT
    letters AS class,
    any(c.caption) AS caption,
    count() AS books,
    quantileExact(0.5)(year) AS median_year
FROM loc_marc_bibliographic AS b
LEFT JOIN (SELECT regexpExtract(class_number, '^([A-Z]{1,3})[0-9]', 1) AS class_letters, any(caption) AS caption
           FROM loc_marc_classification WHERE empty(hierarchy) AND class_letters != ''
           GROUP BY class_letters) AS c
    ON c.class_letters = letters
WHERE collection = 'BooksAll' AND match(lc_call_number, '^[A-Z]{1,3}[0-9]')
GROUP BY class
ORDER BY books DESC
LIMIT 1000;
