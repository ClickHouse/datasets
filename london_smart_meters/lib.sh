# Low Carbon London: half-hourly smart meter readings from 5,567 London households, 2011-2014.
# https://data.london.gov.uk/dataset/smartmeter-energy-use-data-in-london-households
#
# UK Power Networks ran the trial; the London Datastore publishes the result under CC BY 4.0, as
# two zips of the same 167 million readings - one 11 GB CSV, or 168 files of a million rows each.
# This loader takes the partitioned one, because 168 units of work are resumable and one is not.
#
# The archive is partitioned by household, not by time: each file holds about 35 consecutive
# household ids in ascending order, so a file is a clean unit of work and the load is an append.
#
# Not quite perfectly, though - the split is on a round million rows rather than on a household,
# so ONE HOUSEHOLD STRADDLES EACH of the 167 boundaries, part of its history in one file and the
# rest in the next. They are split by time rather than duplicated (the monitor checks the whole
# table and finds no household-timestamp twice), but it is why the ledger's household counts sum
# to 5,733 against the table's 5,566.
#
# The csvs are awkward in three ways and all three are handled positionally rather than by name:
#
#   - CRLF line endings, and a trailing space in the header
#   - every value carries a leading space: ", 0.055 "
#   - the header's fourth column is literally `KWH/hh (per half hour) `, trailing space included,
#     which means CSVWithNames with a structure override matches nothing and returns a table of
#     empty strings rather than an error. Reading as CSV with skip_first_lines=1 and naming the
#     columns by position avoids the whole question.
#
# A reading the meter did not take is published as the string `Null`; toFloat32OrNull keeps it
# apart from a reading of zero.
#
# And they have export seams. Every 31 days, at 00:00, one reading per household appears twice -
# byte for byte identical, values included. Twenty-one such rows per household over the period,
# 0.07% of the data, and they are the publisher stitching monthly extracts together rather than
# two measurements. SELECT DISTINCT removes them; a pair that is NOT identical would survive, and
# the monitor asserts that no household-timestamp appears twice, so a real conflict fails loudly
# instead of being silently resolved here.

LSM_ZIP_URL="${LSM_ZIP_URL:-https://data.london.gov.uk/download/vqm0d/04feba67-f1a3-4563-98d0-f3071e3d56d1/Partitioned%20LCL%20Data.zip}"
LSM_TARIFF_URL="${LSM_TARIFF_URL:-https://data.london.gov.uk/download/vqm0d/14855047-44c2-4856-8a48-e5649200e6ce/Tariffs.xlsx}"
LSM_JOBS="${LSM_JOBS:-4}"

# lsm_members <zip> - the CSV members, in file order.
lsm_members() {
    unzip -Z1 "$1" 2>/dev/null | grep -E '\.csv$' | sort
}

# lsm_select <csv path or '-'> - one row per reading, duplicates removed.
#
# DISTINCT and not GROUP BY: the export seams are exact duplicates, so DISTINCT drops them and
# leaves anything genuinely contradictory as two rows for the monitor to find. The timestamp is
# taken apart by fixed offsets rather than parsed - it is always
# `YYYY-MM-DD HH:MM:SS.0000000`, the seven trailing zeros are noise, and parseDateTimeBestEffort
# returns a DateTime32 that saturates rather than failing on a bad year.
lsm_select() {
    cat <<SQL
SELECT DISTINCT
    household,
    tariff,
    makeDateTime(toUInt16OrZero(substring(ts, 1, 4)), toUInt8OrZero(substring(ts, 6, 2)),
                 toUInt8OrZero(substring(ts, 9, 2)), toUInt8OrZero(substring(ts, 12, 2)),
                 toUInt8OrZero(substring(ts, 15, 2)), 0, 'UTC') AS time,
    toFloat32OrNull(raw) AS kwh
FROM file('$1', CSV, 'household String, tariff String, ts String, raw String')
WHERE match(ts, '^[0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2}:[0-9]{2}')
  AND toYear(time) BETWEEN 2011 AND 2015
SQL
}

# lsm_load_file <zip> <member>
# One member streamed out of the archive, through clickhouse-local, into the table. Nothing is
# written to disk: the member is 50 MB of CSV and the only reason to materialise it would be to
# read it twice.
lsm_load_file() {
    local zip="$1" member="$2"
    local base; base="$(basename "$member")"
    local tmp="$WORK_DIR/$base"
    local qid="lsm-$(echo "$base" | tr -c 'a-zA-Z0-9' '-')-$(date -u +%s)"

    unzip -p "$zip" "$member" > "$tmp" 2>/dev/null || { warn "$base: did not unzip"; rm -f "$tmp"; return 1; }
    local source_rows; source_rows=$(( $(wc -l < "$tmp") - 1 ))
    [ "$source_rows" -gt 0 ] || { warn "$base: empty"; rm -f "$tmp"; return 1; }

    local nulls households
    nulls="$(clickhouse local --input_format_csv_skip_first_lines 1 --query "
        SELECT countIf(toFloat32OrNull(raw) IS NULL)
        FROM file('$tmp', CSV, 'household String, tariff String, ts String, raw String')")"
    households="$(clickhouse local --input_format_csv_skip_first_lines 1 --query "
        SELECT uniqExact(household)
        FROM file('$tmp', CSV, 'household String, tariff String, ts String, raw String')")"

    if ! INSERT_QUERY_ID="$qid" ch_insert_local london_smart_meters "$(lsm_select "$tmp")" \
            --input_format_csv_skip_first_lines 1; then
        warn "$base: the insert failed"
        drop_parts_of london_smart_meters "$qid"
        rm -f "$tmp"; return 1
    fi
    rm -f "$tmp"

    local rows; rows="$(inserted_rows "$qid")"
    if [ "${rows:-0}" = 0 ]; then
        warn "$base: the insert wrote no rows from $source_rows line(s); not recording it"
        drop_parts_of london_smart_meters "$qid"
        return 1
    fi
    # More than a tenth of a percent lost to DISTINCT is not an export seam any more.
    if [ "$(( (source_rows - rows) * 1000 ))" -gt "$source_rows" ]; then
        warn "$base: $((source_rows - rows)) of $source_rows rows were duplicates, which is too many"
        drop_parts_of london_smart_meters "$qid"
        return 1
    fi

    ch_query "INSERT INTO \`$DB\`.london_smart_meters_files (file, households, rows, nulls)
              VALUES ('$base', ${households:-0}, $rows, ${nulls:-0})" >/dev/null
    log "$base: $(printf "%'d" "$rows") rows from $(printf "%'d" "$source_rows") lines, $households households"
}

# lsm_load_tariff <xlsx>
# The dynamic tariff schedule, out of a spreadsheet, without a spreadsheet library.
#
# An xlsx is a zip of XML and this one is about as simple as they come: one sheet, two columns, a
# shared-string table of five entries. Dates are Excel serials counted from 1899-12-30 - the
# epoch Excel actually uses, 1900 minus the leap day it believes in - and the fractional part is
# the time of day, so 41275.5 is noon on 2013-01-01.
lsm_load_tariff() {
    local xlsx="$1" tsv="$WORK_DIR/tariffs.tsv"
    python3 - "$xlsx" "$tsv" <<'PY'
import re, sys, zipfile
from datetime import datetime, timedelta

EPOCH = datetime(1899, 12, 30)
z = zipfile.ZipFile(sys.argv[1])
shared = re.findall(r'<t[^>]*>(.*?)</t>', z.read('xl/sharedStrings.xml').decode('utf8'), re.S)
sheet = z.read('xl/worksheets/sheet1.xml').decode('utf8')

rows = 0
with open(sys.argv[2], 'w') as out:
    for row in re.findall(r'<row[^>]*>(.*?)</row>', sheet, re.S):
        cells = re.findall(r'<c r="([A-Z]+)\d+"([^>]*)><v>([^<]*)</v>', row)
        if len(cells) < 2:
            continue
        by = {col: (attrs, val) for col, attrs, val in cells}
        if 'A' not in by or 'B' not in by:
            continue
        a_attrs, a_val = by['A']
        b_attrs, b_val = by['B']
        if 't="s"' in a_attrs:          # the header row, whose A is a shared string
            continue
        if 't="s"' not in b_attrs:
            raise SystemExit('tariff level is not a shared string: %r' % b_val)
        level = shared[int(b_val)]
        when = EPOCH + timedelta(days=float(a_val))
        # The serials carry floating-point dust; the schedule is on the half hour.
        when += timedelta(seconds=30 - (when.second % 60) if when.second % 60 else 0)
        when = when.replace(second=0, microsecond=0)
        out.write('%s\t%s\n' % (when.strftime('%Y-%m-%d %H:%M:%S'), level))
        rows += 1
if rows < 17000:
    raise SystemExit('only %d tariff rows; the sheet is not what it was' % rows)
sys.stderr.write('tariff rows=%d\n' % rows)
PY
    [ -s "$tsv" ] || die "the tariff spreadsheet produced nothing"
    full_load_file london_smart_meters_tariff "$tsv" TSV
    rm -f "$tsv"
}
