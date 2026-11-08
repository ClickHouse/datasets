-- Every congress since 2003, and how little of what is introduced becomes law.
--
-- Around 3% of bills pass, and the number has been falling. The low point is the 112th
-- (2011-2013) at 284 laws from 12,299 bills, which was the least legislation any modern
-- Congress had produced; the comparison people reach for is the 80th, which Truman called
-- the Do-Nothing Congress and which passed over 900.
-- `enacted`, not `became_law`: an alias that repeats the name of the column it is computed
-- from shadows it for everything after, so the second countIf sees its own UInt64 and the
-- query dies with "Illegal type UInt64 ... the last argument is the condition".
SELECT congress,
       count() AS bills,
       countIf(became_law) AS enacted,
       round(100 * enacted / count(), 2) AS pct_enacted,
       sum(cosponsor_count) AS cosponsorships,
       round(avg(action_count), 1) AS mean_actions
FROM govinfo_bills
GROUP BY congress
ORDER BY congress;
