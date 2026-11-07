-- Where bills die.
--
-- `action_count` is the length of a bill's life, and the floor is 2: introduction and
-- referral are recorded as separate actions, so every bill has at least those. The median is
-- 4 — introduced, referred, and perhaps sent down to a subcommittee — and that is where two
-- thirds of all legislation stops. Nothing with fewer than five actions has ever become law.
--
-- The tail is long: the 99th percentile is 31 actions and the maximum is 366.
SELECT multiIf(action_count <= 4, 'a. 2-4   introduced and referred, and that was that',
               action_count <= 10, 'b. 5-10  some committee activity',
               action_count <= 30, 'c. 11-30 moved in one chamber or both',
               'd. 31+   fully legislated') AS fate,
       count() AS bills,
       round(100 * count() / sum(count()) OVER (), 2) AS pct,
       countIf(became_law) AS became_law,
       max(action_count) AS most_actions
FROM govinfo_bills
GROUP BY fate
ORDER BY fate;
