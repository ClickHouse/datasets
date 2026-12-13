-- Cell towers by mobile country code (310 = USA, 262 = Germany, 250 = Russia, ...).
SELECT mcc, count() AS c FROM cell_towers GROUP BY mcc ORDER BY c DESC LIMIT 1000;
