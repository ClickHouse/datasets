-- Q2.4: During the last 3 months, which clients have made an excessive number of requests?
SELECT client_ip, count() AS num_requests
FROM mgbench_logs2 WHERE log_time >= toDateTime('2012-10-01 00:00:00')
GROUP BY client_ip HAVING num_requests >= 100000 ORDER BY num_requests DESC;
