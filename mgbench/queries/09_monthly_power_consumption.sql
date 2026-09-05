-- Q3.6: For each device category, what are the monthly power consumption metrics?
SELECT yr, mo,
       sum(coffee_hourly_avg) AS coffee_monthly_sum, avg(coffee_hourly_avg) AS coffee_monthly_avg,
       sum(printer_hourly_avg) AS printer_monthly_sum, avg(printer_hourly_avg) AS printer_monthly_avg,
       sum(projector_hourly_avg) AS projector_monthly_sum, avg(projector_hourly_avg) AS projector_monthly_avg,
       sum(vending_hourly_avg) AS vending_monthly_sum, avg(vending_hourly_avg) AS vending_monthly_avg
FROM (
  SELECT dt, yr, mo, hr, avg(coffee) AS coffee_hourly_avg, avg(printer) AS printer_hourly_avg,
         avg(projector) AS projector_hourly_avg, avg(vending) AS vending_hourly_avg
  FROM (
    SELECT toDate(log_time) AS dt, toYear(log_time) AS yr, toMonth(log_time) AS mo, toHour(log_time) AS hr,
           if(device_name LIKE 'coffee%', event_value, NULL) AS coffee,
           if(device_name LIKE 'printer%', event_value, NULL) AS printer,
           if(device_name LIKE 'projector%', event_value, NULL) AS projector,
           if(device_name LIKE 'vending%', event_value, NULL) AS vending
    FROM mgbench_logs3 WHERE device_type = 'meter'
  ) AS r
  GROUP BY dt, yr, mo, hr
) AS s
GROUP BY yr, mo ORDER BY yr, mo;
