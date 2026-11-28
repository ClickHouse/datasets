-- Who put "BREAKING" on screen first? For every hour in which at least two channels did, the
-- channel that was first and its lead in seconds over the next one; then how often each led.
WITH firsts AS
(
    SELECT toStartOfHour(time) AS hour, channel, min(time) AS first_seen
    FROM third_eye_chyrons
    WHERE text LIKE '%BREAKING%'
    GROUP BY hour, channel
)
SELECT leader, count() AS hours_led, round(avg(lead_seconds)) AS avg_lead_seconds
FROM
(
    SELECT hour,
           argMin(channel, first_seen) AS leader,
           arraySort(groupArray(first_seen)) AS t,
           t[2] - t[1] AS lead_seconds
    FROM firsts
    GROUP BY hour
    HAVING length(t) >= 2
)
GROUP BY leader
ORDER BY hours_led DESC;
