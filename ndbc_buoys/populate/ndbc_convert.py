#!/usr/bin/env python3
"""Turn one NDBC standard-meteorological file into canonical TSV on stdout.

The archive's format drifted over forty years and every variant is still served:

    1985  YY MM DD hh WD   WSPD GST WVHT DPD APD MWD BAR  ATMP WTMP DEWP VIS
    1999  YYYY MM DD hh WD  ...                            (four-digit year)
    2006  YYYY MM DD hh mm WD ...                     VIS TIDE   (minutes, tide)
    2023  #YY MM DD hh mm WDIR ... PRES ...            (commented header, units line)

So the columns come from each file's own header rather than from their position: WD and WDIR are the
same thing, so are BAR and PRES, a two-digit year is 19xx, and a column a given year does not have
comes out empty.

Missing values are written as all-nines, but the sentinel differs per column, and it has to be matched
per column rather than by pattern: 999 means "no reading" for a wind direction, while 99 is a perfectly
good one.

Usage: ndbc_convert.py <station> < file.txt
"""
import sys

ALIASES = {"WD": "WDIR", "BAR": "PRES", "YY": "YEAR", "YYYY": "YEAR", "#YY": "YEAR", "#YYYY": "YEAR"}
SENTINEL = {
    "WDIR": 999, "WSPD": 99, "GST": 99, "WVHT": 99, "DPD": 99, "APD": 99, "MWD": 999,
    "PRES": 9999, "ATMP": 999, "WTMP": 999, "DEWP": 999, "VIS": 99, "TIDE": 99,
}
INTEGER = {"WDIR", "MWD"}
OUT = ["WDIR", "WSPD", "GST", "WVHT", "DPD", "APD", "MWD", "PRES", "ATMP", "WTMP", "DEWP", "VIS", "TIDE"]

def main():
    station = sys.argv[1]
    out, names = sys.stdout, None
    for line in sys.stdin:
        line = line.rstrip("\n")
        if not line.strip():
            continue
        if line.startswith("#"):
            if names is None:                       # the first # line is the header
                names = [ALIASES.get(c, c) for c in line.split()]
            continue                                # any later # line is the units row
        fields = line.split()
        if names is None:                           # pre-2007 files have a bare header
            names = [ALIASES.get(c, c) for c in fields]
            continue
        if len(fields) < len(names):
            continue
        row = dict(zip(names, fields))
        try:
            year = int(row["YEAR"])
            year += 1900 if year < 100 else 0
            ts = "%04d-%02d-%02d %02d:%02d:00" % (
                year, int(row["MM"]), int(row["DD"]), int(row["hh"]), int(row.get("mm", 0)))
        except (KeyError, ValueError):
            continue
        values = []
        for name in OUT:
            v = row.get(name, "").strip()
            # The archive zero-pads: "037" for a direction, "01.20" for a wave height. ClickHouse reads
            # a leading zero as the whole integer and calls the rest garbage, so emit canonical numbers.
            try:
                f = float(v)
                if f == SENTINEL[name]:
                    values.append("\\N")
                elif name in INTEGER:
                    # A few stations emit impossible bearings (-639 has been seen). A direction that is
                    # not a compass bearing is not a reading.
                    values.append(str(int(f)) if 0 <= f <= 360 else "\\N")
                else:
                    values.append(repr(f) if f != int(f) else str(int(f)))
            except ValueError:
                values.append("\\N")
        out.write(station + "\t" + ts + "\t" + "\t".join(values) + "\n")

main()
