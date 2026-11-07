-- Who actually writes United States law.
--
-- Congress passes a few hundred laws a year. The Federal Register prints about thirty
-- thousand documents a year, of which three thousand or so are final rules — and a final
-- rule has the force of law. This is the other, larger half of the legal system, and it is
-- made by agencies rather than by legislators.
--
-- `pages` is the better measure of weight than `documents`: a notice of a committee meeting
-- is one page and a Medicare payment rule is four hundred. By that measure Health and Human
-- Services is the largest regulator in the government, at 271,689 pages since 2000 — but it
-- has issued 3,807 final rules against the Environmental Protection Agency's 12,853 and the
-- Department of Transportation's 21,802. HHS writes fewer rules and much longer ones.
SELECT agency,
       count() AS documents,
       countIf(doc_type = 'rule') AS final_rules,
       countIf(doc_type = 'proposed_rule') AS proposed_rules,
       sum(greatest(page_end - page_start, 0) + 1) AS pages,
       round(avg(length(text))) AS mean_chars
FROM govinfo_fr_documents
WHERE agency != '' AND page_start > 0
GROUP BY agency
ORDER BY pages DESC
LIMIT 25;
