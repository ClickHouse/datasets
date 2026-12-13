-- Mean temperature of every station (the climatology table), coldest first.
SELECT station, name, lat, lon, temperature, obs FROM isd_stations WHERE obs > 100000 ORDER BY temperature LIMIT 1000;
