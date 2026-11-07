-- Every congress since 2003, and how little of what is introduced becomes law.
--
-- Around 3% of bills pass, and the number has been falling. The low point is the 112th
-- (2011-2013) at 284 laws from 12,299 bills, which was the least legislation any modern
-- Congress had produced; the comparison people reach for is the 80th, which Truman called
-- the Do-Nothing Congress and which passed over 900.
SELECT congress,
       count() AS bills,
       countIf(became_law) AS became_law,
       round(100 * countIf(became_law) / count(), 2) AS pct_enacted,
       sum(cosponsor_count) AS cosponsorships,
       round(avg(action_count), 1) AS mean_actions
FROM govinfo_bills
GROUP BY congress
ORDER BY congress;
