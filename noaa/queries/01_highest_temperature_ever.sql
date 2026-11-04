-- Highest temperatures ever recorded (56.7 C at Furnace Creek, Death Valley, 1913).
SELECT tempMax / 10 AS maxTemp, location, name, date FROM noaa WHERE tempMax > 500 ORDER BY tempMax DESC, date ASC LIMIT 1000;
