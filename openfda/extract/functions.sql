-- A date is accepted only if it formats back to the digits it was read from: every conversion function
-- turns an impossible one, such as 20231341, into some other day instead of refusing it. Those become NULL. But
-- a value that is not eight digits, such as a year alone, stops the load: its column has to be a String.
-- Seven, nine or ten digits are a slip in a full date - "201001004", "2009103009", three of 14 files of
-- drug labels since the end of 2026 - and become NULL like an impossible one. Twelve or fourteen are
-- a date with a time, "202607150715": the date is taken.
CREATE OR REPLACE FUNCTION fda_digits AS s -> if(position(s, '/') > 0,
    concat(splitByChar('/', s)[3], leftPad(splitByChar('/', s)[1], 2, '0'), leftPad(splitByChar('/', s)[2], 2, '0')),
    replaceRegexpOne(replaceAll(s, '-', ''), '^([0-9]{8})([0-9]{4}|[0-9]{6})$', '\\1'));
CREATE OR REPLACE FUNCTION fda_day AS n -> if(throwIf(n != '' AND NOT match(n, '^[0-9]{7,10}$'), 'a date is not a full date') = 0
    AND length(n) = 8 AND formatDateTime(toDate32OrNull(n), '%Y%m%d') = n, toDate32OrNull(n), NULL);
CREATE OR REPLACE FUNCTION fda_date AS s -> fda_day(fda_digits(s));
-- A known code to its name; an unknown one stays as it is.
CREATE OR REPLACE FUNCTION fda_flag AS s -> CAST(multiIf(s = '1', true, s = '2', false, NULL), 'Nullable(Bool)');
CREATE OR REPLACE FUNCTION fda_float AS s -> toFloat64OrNull(s);
