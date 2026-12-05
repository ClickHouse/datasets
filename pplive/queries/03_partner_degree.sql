-- The overlay's degree distribution: how many partners a peer reported in one answer.
SELECT
    length(partners) AS partner_count,
    count() AS answers,
    round(100 * answers / sum(answers) OVER (), 2) AS percent
FROM pplive_partners
GROUP BY partner_count
ORDER BY partner_count;
