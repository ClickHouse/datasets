-- What is in GEOROC: rows, files and papers per compilation and material
-- Material codes as GEOROC publishes them: WR whole rock, GL volcanic glass, MIN mineral, INC
-- inclusion. The tectonic-setting compilations are mostly whole rock; Minerals and Melt
-- Inclusions are their own compilations.
SELECT replaceOne(compilation, 'GEOROC Compilation: ', '') AS compilation,
       material,
       count() AS rows,
       uniqExact(file) AS files,
       length(groupUniqArrayArray(citations)) AS papers
FROM georoc_samples
GROUP BY ALL
HAVING rows >= 1000
ORDER BY compilation, rows DESC;
