-- The Mars effect, computed from scratch: where Mars stood in the sky at 21,481 births.
--
-- Gauquelin cut the daily path of Mars into 36 sectors, counted from its rise: 1-18 above the
-- horizon, 19-36 below. His claim was that sports champions are born more often just after Mars
-- rises (36, 1-3) or culminates (9-12). Here Mars is placed from the Keplerian elements JPL
-- publishes for 1800-2050, then turned into a sector with the sidereal time, longitude and
-- latitude of each birth. Compare the rate for athletes with everyone else's, not with 8 / 36:
-- Mars spends unequal time in the sectors, and births are not spread evenly over the day.
-- The sectors agree with the ones Suitbert Ertel published to within one for 95% of his athletes.
-- An excess here is not evidence for astrology: these are the samples the dispute was about, and
-- how the champions in them were chosen is what the critics objected to.
WITH
    births AS
    (
        SELECT
            id, occupations,
            radians(birth_latitude) AS lat, birth_longitude AS lon,
            birth_julian_day - 2451545 AS d, d / 36525 AS T,
            -- Earth: mean longitude, longitude of perihelion, eccentricity
            radians(100.46457166 + 35999.37244981 * T) AS Le, radians(102.93768193 + 0.32327364 * T) AS we,
            0.01671123 - 0.00004392 * T AS ee,
            -- Mars, with its inclination and node
            radians(-4.55343205 + 19140.30268499 * T) AS Lm, radians(-23.94362959 + 0.44441088 * T) AS wm,
            0.0933941 + 0.00007882 * T AS em,
            radians(1.84969142 - 0.00813131 * T) AS im, radians(49.55953891 - 0.29257343 * T) AS nm
        FROM gauquelin_persons
        WHERE birth_julian_day IS NOT NULL AND birth_longitude BETWEEN -180 AND 180
    ),
    orbits AS
    (
        SELECT
            *,
            -- true longitude by the equation of the centre, and distance from the Sun in au
            Le - we AS Me, Lm - wm AS Mm,
            Le + (2 * ee - pow(ee, 3) / 4) * sin(Me) + 1.25 * ee * ee * sin(2 * Me) AS le,
            Lm + (2 * em - pow(em, 3) / 4) * sin(Mm) + (1.25 * pow(em, 2) - 11 / 24 * pow(em, 4)) * sin(2 * Mm)
               + 13 / 12 * pow(em, 3) * sin(3 * Mm) + 103 / 96 * pow(em, 4) * sin(4 * Mm) AS lm,
            1.00000261 * (1 - ee * ee) / (1 + ee * cos(le - we)) AS re,
            1.52371034 * (1 - em * em) / (1 + em * cos(lm - wm)) AS rm
        FROM births
    ),
    sky AS
    (
        SELECT
            id, occupations, lat,
            -- Mars as seen from the Earth, in the ecliptic, then in the equator of the date
            rm * (cos(nm) * cos(lm - nm) - sin(nm) * sin(lm - nm) * cos(im)) - re * cos(le) AS x,
            rm * (sin(nm) * cos(lm - nm) + cos(nm) * sin(lm - nm) * cos(im)) - re * sin(le) AS y,
            rm * sin(lm - nm) * sin(im) AS z,
            atan2(y, x) + radians(1.396971 * T) AS elon, atan2(z, sqrt(x * x + y * y)) AS elat,
            radians(23.439291 - 0.0130042 * T) AS eps,
            asin(sin(elat) * cos(eps) + cos(elat) * sin(eps) * sin(elon)) AS decl,
            atan2(sin(elon) * cos(eps) - tan(elat) * sin(eps), cos(elon)) AS ra,
            radians(280.46061837 + 360.98564736629 * d + lon) AS sidereal,
            -- hour angle in (-pi, pi], and the half of the day arc Mars spends above the horizon
            atan2(sin(sidereal - ra), cos(sidereal - ra)) AS hour_angle,
            acos(greatest(-1., least(1., -tan(lat) * tan(decl)))) AS half_day
        FROM orbits
    ),
    sectors AS
    (
        SELECT
            id, occupations,
            1 + toUInt8(least(35., floor(if(abs(hour_angle) < half_day,
                18 * (hour_angle + half_day) / (2 * half_day),
                18 + 18 * (if(hour_angle > 0, hour_angle, hour_angle + 2 * pi()) - half_day) / (2 * (pi() - half_day)))))) AS sector
        FROM sky
    )
SELECT
    multiIf(id IN (SELECT person_id FROM gauquelin_records WHERE source IN ('a1', 'd6', '3a_sports', 'cfepp-final3', 'rawlins-ertel-irving')), 'athlete',
            hasAny(occupations, ['physician', 'scientist']), 'physician or scientist',
            has(occupations, 'military-personnel'), 'military',
            hasAny(occupations, ['painter', 'musician', 'actor', 'writer', 'singer']), 'artist or writer',
            has(occupations, 'politician'), 'politician', 'other') AS profession,
    count() AS births,
    countIf(sector IN (36, 1, 2, 3, 9, 10, 11, 12)) AS in_key_sectors,
    round(100 * in_key_sectors / births, 1) AS percent,
    round(100 * sqrt(percent / 100 * (1 - percent / 100) / births), 1) AS standard_error
FROM sectors
GROUP BY profession
ORDER BY percent DESC;
