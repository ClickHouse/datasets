-- The shape of science on arXiv. The top-level archive is the part of the category before the
-- dot, so cs.LG and cs.CV both count as cs - which is how the growth of machine learning shows
-- up against physics, the archive's original and for years only subject.
SELECT toYear(created) AS year,
       countIf(arch = 'cs') AS cs, countIf(arch = 'math') AS math,
       countIf(arch LIKE '%ph%' OR arch IN ('hep-th','hep-ph','hep-ex','gr-qc','nucl-th')) AS physics,
       countIf(arch = 'stat') AS stat, countIf(arch = 'q-bio') AS q_bio,
       countIf(arch = 'econ' OR arch = 'q-fin') AS econ_fin
FROM (SELECT created, splitByChar('.', primary_category)[1] AS arch FROM arxiv_papers)
WHERE created BETWEEN toDate('1991-08-01') AND today()
GROUP BY year ORDER BY year
FORMAT Chart;
