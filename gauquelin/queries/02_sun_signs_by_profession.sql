-- Is there a sign for it? Sun signs of five professions, against an even spread.
--
-- `ratio` is 1.00 when a profession has as many births under a sign as the days the Sun spends in
-- it would give, and `z` is how many standard errors away from that it is. With 60 cells, about
-- three beyond 2 are expected by chance alone. There are a few more than that, because births are not
-- even over the year to begin with, which no planet is needed to explain. The dates are the usual newspaper ones.
WITH signs AS
(
    SELECT
        arrayJoin(arrayFilter(o -> o IN ('military-personnel', 'physician', 'politician', 'painter', 'football-player'), occupations)) AS profession,
        toMonth(birth_date) * 100 + toDayOfMonth(birth_date) AS md,
        multiIf(md < 120, 'Capricorn', md < 219, 'Aquarius', md < 321, 'Pisces', md < 420, 'Aries',
                md < 521, 'Taurus', md < 621, 'Gemini', md < 723, 'Cancer', md < 823, 'Leo',
                md < 923, 'Virgo', md < 1023, 'Libra', md < 1122, 'Scorpio', md < 1222, 'Sagittarius', 'Capricorn') AS sign,
        transform(sign, ['Aquarius', 'Pisces', 'Aries', 'Taurus', 'Gemini', 'Cancer', 'Leo', 'Virgo', 'Libra', 'Scorpio', 'Sagittarius', 'Capricorn'],
                        [30, 30.24, 30, 31, 31, 32, 31, 31, 30, 30, 30, 29], 0.) / 365.24 AS share_of_year
    FROM gauquelin_persons
    WHERE birth_date IS NOT NULL
)
SELECT
    profession,
    sign,
    count() AS births,
    round(sum(births) OVER (PARTITION BY profession) * any(share_of_year), 1) AS expected,
    round(births / expected, 2) AS ratio,
    round((births - expected) / sqrt(expected), 1) AS z
FROM signs
GROUP BY profession, sign
ORDER BY abs(z) DESC;
