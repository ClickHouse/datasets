-- Q2.5: What are the daily unique visitors?
SELECT toDate(log_time) AS dt, uniqExact(client_ip) FROM mgbench_logs2 GROUP BY dt ORDER BY dt;
