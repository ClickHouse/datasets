-- Founder mutations: variants far more common in one genetic ancestry group than in everyone
-- else - the signature of a population bottleneck. Passing exome variants whose frequency in their
-- most frequent group is at least 50 times the frequency in all other groups pooled.
SELECT
    chrom,
    pos,
    ref,
    alt,
    arrayStringConcat(arrayDistinct(arrayFilter(x -> x != '', arrayMap(t -> t.symbol, vep))), ',') AS genes,
    grpmax,
    round(AF_grpmax * 100, 3) AS af_in_group_pct,
    round((AC - AC_grpmax) / greatest(AN - AN_grpmax, 1) * 100, 4) AS af_elsewhere_pct
FROM datasets.gnomad_exomes
WHERE empty(filters) AND AC_grpmax >= 20 AND AF_grpmax > 0.005
  AND AF_grpmax > 50 * (AC - AC_grpmax) / greatest(AN - AN_grpmax, 1)
ORDER BY AF_grpmax DESC
LIMIT 1000;
