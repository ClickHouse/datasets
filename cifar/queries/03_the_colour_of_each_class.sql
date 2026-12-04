-- The average colour of each CIFAR-10 class, from the pixels alone.
--
-- The planar layout makes this one aggregate: the first 1,024 bytes of an image are its red
-- plane, the next 1,024 green, the last 1,024 blue. Averaging each third over a class says how
-- much of a "classifier" is really a background detector. Airplanes and ships are photographed
-- against sky and water and are the only two classes with more blue than red, by 16 points;
-- frogs and deer, against earth and undergrowth, are the least blue of all, 32 and 24 points
-- below their red. The vehicles sit in between. A model that has learnt the background is the
-- one that fails on a ship in dry dock.
SELECT label_name,
       round(avg(arrayAvg(arraySlice(p, 1, 1024))), 1) AS red,
       round(avg(arrayAvg(arraySlice(p, 1025, 1024))), 1) AS green,
       round(avg(arrayAvg(arraySlice(p, 2049, 1024))), 1) AS blue,
       round(blue - red, 1) AS blue_minus_red
FROM (SELECT label_name, reinterpret(pixels, 'Array(UInt8)') AS p FROM cifar10)
GROUP BY label_name
ORDER BY blue_minus_red DESC;
