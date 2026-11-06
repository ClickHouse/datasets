-- Nearly twenty thousand ejections since 1889, and what they were for.
--
-- Bobby Cox managed the Braves for 25 years and was ejected 165 times, which is the record
-- and is not close. The reasons are the compiler's own words, so they vary in wording, but
-- the shape of the list does not: arguing about balls and strikes is most of it, and has been
-- since the nineteenth century.
SELECT e.ejectee_name AS ejectee,
       multiIf(e.job = 'M', 'manager', e.job = 'P', 'player', e.job = 'C', 'coach', e.job) AS role,
       count() AS ejections,
       min(toYear(e.date)) AS first,
       max(toYear(e.date)) AS last,
       topK(3)(e.reason) AS usual_reasons
FROM retrosheet_ejections AS e
GROUP BY e.ejectee_id, ejectee, role
ORDER BY ejections DESC
LIMIT 20;
