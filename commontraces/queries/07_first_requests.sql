-- What people ask first: the length of the first message of the user, and how long the session became.
SELECT
    multiIf(length_utf8 < 50, '1: under 50 characters', length_utf8 < 200, '2: 50 to 199', length_utf8 < 1000, '3: 200 to 999',
        length_utf8 < 5000, '4: 1000 to 4999', '5: 5000 and more') AS first_request,
    count() AS traces,
    round(quantile(0.5)(messages)) AS median_messages,
    round(quantile(0.5)(requests)) AS median_requests
FROM
(
    SELECT
        trace_id,
        lengthUTF8(argMinIf(content, step, role = 'user')) AS length_utf8,
        count() AS messages,
        countIf(role = 'user') AS requests
    FROM commontraces_messages
    GROUP BY trace_id
    HAVING requests > 0
)
GROUP BY first_request
ORDER BY first_request;
