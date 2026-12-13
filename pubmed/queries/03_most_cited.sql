-- The most cited papers, counted from the reference lists publishers deposited rather than
-- from anyone's citation index. It is a lower bound: a reference only appears here if the
-- citing journal deposited its bibliography with NCBI, which is a publisher-by-publisher
-- matter and thins out going backwards.
SELECT r.ref_pmid AS pmid,
       count() AS cited_by,
       any(p.title) AS title,
       any(p.journal) AS journal,
       any(toYear(p.pub_date)) AS year
FROM pubmed_references AS r
INNER JOIN pubmed AS p ON p.pmid = r.ref_pmid
WHERE r.ref_pmid > 0
GROUP BY pmid
ORDER BY cited_by DESC
LIMIT 1000;
