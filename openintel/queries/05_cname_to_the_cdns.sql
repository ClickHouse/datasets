-- How much of the Web is a CNAME to somebody else's infrastructure, and to whose. A CNAME at the
-- apex used to be impossible; the CDNs made it normal, and this is that shift as a count.
SELECT
    toStartOfQuarter(date) AS quarter,
    multiIf(cname_name LIKE '%.cloudflare.net.', 'Cloudflare',
            cname_name LIKE '%.akamaiedge.net.' OR cname_name LIKE '%.akamai.net.' OR cname_name LIKE '%.edgekey.net.', 'Akamai',
            cname_name LIKE '%.cloudfront.net.', 'CloudFront',
            cname_name LIKE '%.fastly.net.' OR cname_name LIKE '%.fastlylb.net.', 'Fastly',
            cname_name LIKE '%.azureedge.net.' OR cname_name LIKE '%.trafficmanager.net.', 'Azure',
            'other') AS provider,
    uniqExact(query_name) AS domains
FROM openintel_fdns
WHERE response_type = 'CNAME' AND cname_name != '' AND basis = 'toplist'
GROUP BY quarter, provider
HAVING provider != 'other'
ORDER BY quarter, domains DESC
FORMAT Chart
SETTINGS chart_y = 'domains', chart_series = 'provider';
