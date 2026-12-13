-- What a million CIA documents are about, by the words in their titles.
--
-- The titles are the agency's own filing labels, typed in capitals on a cover sheet, so they
-- are terse and repetitive in a way that makes them unusually countable.
--
-- The most common word in the titles of a million declassified CIA documents is SANITIZED,
-- on 78,495 of them: the word for having been redacted is more common than LETTER, REPORT or
-- INTELLIGENCE. UNTITLED is fifth, on 43,781. The rest of the list is the machinery of the
-- agency rather than its subjects - cables, meetings, abstracts, translations - with SOVIET
-- the first word in it that is about anything.
SELECT word,
       count() AS documents,
       min(toYear(doc_date)) AS first_year,
       max(toYear(doc_date)) AS last_year
FROM (
    SELECT arrayJoin(splitByNonAlpha(upper(title))) AS word, doc_date
    FROM cia_documents
    WHERE doc_date > '1900-01-01'
)
WHERE length(word) > 4
GROUP BY word
ORDER BY documents DESC
LIMIT 1000;
