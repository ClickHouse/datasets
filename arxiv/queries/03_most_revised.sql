-- Papers their authors could not leave alone. length(versions.version) is the revision count,
-- and the gap between v1 and the last version is how long they kept at it.
SELECT id, title, length(versions.version) AS versions,
       created, updated, dateDiff('day', created, updated) AS days_revising, primary_category
FROM arxiv_papers
WHERE created > toDate('1991-08-01')
ORDER BY versions DESC, days_revising DESC LIMIT 1000;
