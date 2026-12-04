-- How much ink each class takes, without decoding anything but the bytes.
--
-- reinterpret() turns the 784-byte String into an Array(UInt8) in one step, and the rest is
-- array arithmetic. A 1 is a single stroke and lights 86 pixels; a 0 is a loop round most of the
-- field and lights 192. In fashion_mnist the extremes are sandals (252) and pullovers (509).
SELECT label,
       round(avg(arrayCount(p -> p > 0, px))) AS lit_pixels,
       round(avg(arraySum(px)) / 255) AS ink_in_full_pixels
FROM (SELECT label, reinterpret(pixels, 'Array(UInt8)') AS px FROM mnist)
GROUP BY label
ORDER BY label;
