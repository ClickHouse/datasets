-- Raw hourly observations of one station for one day.
SELECT MeasuredDate, StnPres, Tx, Td, RH, WS, WD, WSGust, WDGust, Precp
FROM tw_weather
WHERE StationId = 'C0UB10' AND MeasuredDate >= '2023-12-23' AND MeasuredDate < '2023-12-24'
ORDER BY MeasuredDate;
