-- Q1.1: What is the CPU/network utilization for each web server since midnight?
SELECT machine_name,
       min(cpu) AS cpu_min, max(cpu) AS cpu_max, avg(cpu) AS cpu_avg,
       min(net_in) AS net_in_min, max(net_in) AS net_in_max, avg(net_in) AS net_in_avg,
       min(net_out) AS net_out_min, max(net_out) AS net_out_max, avg(net_out) AS net_out_avg
FROM (
  SELECT machine_name, coalesce(cpu_user, 0.0) AS cpu, coalesce(bytes_in, 0.0) AS net_in, coalesce(bytes_out, 0.0) AS net_out
  FROM mgbench_logs1
  WHERE machine_name IN ('anansi', 'aragog', 'urd') AND log_time >= toDateTime('2017-01-11 00:00:00')
) AS r
GROUP BY machine_name;
