-- A date is accepted only if it formats back to the digits it was read from: every conversion function
-- turns an impossible one, such as 20231341, into some other day instead of refusing it.
CREATE OR REPLACE FUNCTION fda_digits AS s -> if(position(s, '/') > 0,
    concat(splitByChar('/', s)[3], leftPad(splitByChar('/', s)[1], 2, '0'), leftPad(splitByChar('/', s)[2], 2, '0')),
    replaceAll(s, '-', ''));
CREATE OR REPLACE FUNCTION fda_day AS n -> if(formatDateTime(toDate32OrNull(n), '%Y%m%d') = n, toDate32OrNull(n), NULL);
CREATE OR REPLACE FUNCTION fda_date AS s -> fda_day(fda_digits(s));
-- A known code to its name; an unknown one stays as it is.
CREATE OR REPLACE FUNCTION fda_flag AS s -> CAST(multiIf(s = '1', true, s = '2', false, NULL), 'Nullable(Bool)');
CREATE OR REPLACE FUNCTION fda_float AS s -> toFloat64OrNull(s);
