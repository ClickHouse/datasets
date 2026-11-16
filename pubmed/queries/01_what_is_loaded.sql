-- What is in the table, and how much of PubMed is the indexed MEDLINE core.
SELECT status,
       count() AS citations,
       countIf(notEmpty(abstract)) AS with_abstract,
       countIf(length(mesh.ui) > 0) AS with_mesh,
       countIf(notEmpty(pmc)) AS in_pubmed_central,
       min(pub_date) AS earliest,
       max(pub_date) AS latest
FROM pubmed FINAL
WHERE deleted = 0
GROUP BY status
ORDER BY citations DESC;
