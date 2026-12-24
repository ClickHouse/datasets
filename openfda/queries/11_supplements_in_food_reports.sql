-- Kinds of food and supplements in adverse event reports, with the most common reactions to each.
SELECT p.industry_name AS industry, uniqExact(report_number) AS reports, topK(5)(arrayJoin(reactions)) AS most_common
FROM openfda_food_events
ARRAY JOIN products AS p
WHERE p.role = 'SUSPECT'
GROUP BY industry
ORDER BY reports DESC;
