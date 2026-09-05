-- Driver pay per hour for Uber (HV0003) and Lyft (HV0005), by year.
SELECT toYear(pickup_datetime) AS year, hvfhs_license_num, count() AS trips, round(sum(driver_pay) / (sum(trip_time) / 3600), 2) AS driver_pay_per_hour, round(avg(trip_miles), 2) AS avg_miles
FROM nyc_taxi_fhvhv WHERE hvfhs_license_num IN ('HV0003', 'HV0005') AND trip_time > 0 GROUP BY year, hvfhs_license_num ORDER BY year, hvfhs_license_num;
