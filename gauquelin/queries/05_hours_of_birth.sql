-- The hour on the certificate, by the minute it was rounded to.
--
-- Everything astrological rests on the time of birth, and it is rarely better than the hour: a
-- registrar wrote down what he was told, and seven certificates in ten give a full hour. Mars crosses a sector in 40 minutes.
SELECT
    toUInt8(extract(birth_local, ' (\\d\\d):')) % 24 AS hour,
    count() AS births,
    countIf(extract(birth_local, ':(\\d\\d)') = '00') AS on_the_hour,
    round(100 * on_the_hour / births, 1) AS percent_on_the_hour
FROM gauquelin_persons
WHERE match(birth_local, ' \\d\\d:\\d\\d')
GROUP BY hour
ORDER BY hour;
