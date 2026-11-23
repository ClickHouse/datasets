-- What is not here and why: locations whose recorded licence does not allow commercial use or
-- redistribution, by provider.
SELECT provider, excluded_because, count() AS locations
FROM openaq_locations WHERE NOT included
GROUP BY provider, excluded_because ORDER BY locations DESC LIMIT 30;
