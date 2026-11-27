-- Searching sequences with a regular expression. The P-loop (Walker A) motif, G-x(4)-G-K-[ST],
-- binds ATP or GTP and is one of the most common motifs in biology. How many reviewed proteins in
-- each kingdom carry it, and in which protein families (from the SIMILARITY comment)?
SELECT
    lineage[1] AS superkingdom,
    count() AS with_p_loop,
    topK(8)(extract(arrayFirst(c -> c.topic = 'SIMILARITY', comment_topics).text, 'to the ([^.]+?) family')) AS families
FROM datasets.uniprot_proteins
WHERE reviewed AND match(sequence, 'G.{4}GK[ST]')
GROUP BY superkingdom
ORDER BY with_p_loop DESC;
