-- The members who put their name to the most legislation.
--
-- Sponsoring and cosponsoring are different acts: a sponsor writes the bill, a cosponsor
-- signs a colleague's. Cosponsorship is cheap and some members do thousands of it, which
-- makes the ratio between the two columns more interesting than either.
SELECT any(full_name) AS member,
       any(party) AS party,
       any(state) AS state,
       countIf(role = 'sponsor') AS sponsored,
       countIf(role = 'cosponsor') AS cosponsored,
       uniqExact(congress) AS congresses
FROM govinfo_bill_sponsors
WHERE bioguide_id != ''
GROUP BY bioguide_id
ORDER BY sponsored DESC
LIMIT 20;
