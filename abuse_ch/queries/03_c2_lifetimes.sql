-- How long the botnet command-and-control servers Feodo Tracker followed stayed up, by family:
-- QakBot's 4,700 servers were online a median of 4 days - its C2 layer was made of short-lived
-- infected machines - while Dridex's lasted 44 days and one Emotet server 1,372. The ports show
-- the habits: QakBot on 443, 2222 and 995, Emotet on 8080, Pikabot on high ports.
SELECT
    malware,
    count() AS servers,
    countIf(last_online IS NULL) AS never_confirmed_online,
    round(quantile(0.5)(dateDiff('day', toDate(first_seen), last_online))) AS median_days_online,
    max(dateDiff('day', toDate(first_seen), last_online)) AS longest_days_online,
    topK(3)(port) AS common_ports
FROM datasets.abuse_ch_feodo_c2
GROUP BY malware
ORDER BY servers DESC
