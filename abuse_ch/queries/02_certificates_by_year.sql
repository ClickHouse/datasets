-- Twelve years of the SSL Blacklist: certificates listed per year, how many families they came
-- from, and the three most listed. Banking trojans (KINS, Shylock, Dridex) in 2014-2016, remote
-- access trojans (AsyncRAT, QuasarRAT) from 2020, and a jump in 2025-2026 to over 2,600 a year
-- from 72 and then 114 families, led by information stealers (LummaStealer, Vidar).
SELECT
    toYear(listed_at) AS year,
    count() AS certificates,
    uniqExact(malware) AS families,
    topK(3)(malware) AS top_families
FROM datasets.abuse_ch_ssl_certificates
GROUP BY year
ORDER BY year
