"""A DS140 / DS896 workbook -> JSONEachRow rows for usgs_minerals_series.

    python3 -I xlsx.py <file.xlsx> <series> <file name>    rows on stdout, a JSON summary on stderr

Standard library only: an .xlsx is a zip of XML, and these workbooks are plain tables - no
formulas worth evaluating (cached values are read), no merged data cells.

Every DS140 workbook has the same shape, which is what this relies on and checks:

    a title block      the commodity name, "Statistic: ...", the compiler, the last update
    one header row     starts with "Year", then one column per statistic - "Production",
                       "Imports", "Exports", "Apparent consumption", "Unit value ($/t)",
                       "Unit value (98$/t)", ... - each header often carrying its unit
    one row per year   the year in the first column, then the numbers
    footnotes          below the table, keyed by the superscripts in the headers

A workbook can hold several sheets of that shape (DS896, the world tables, does). Each data cell
becomes one row: (sheet, year, statistic, value) with the statistic's header text verbatim and
the unit parsed out of it where it says one. A cell the USGS left empty, or filled with a note
such as "NA" or "W" (withheld), keeps the note in `value_text` and NULL in `value`; nothing is
dropped silently.
"""
import json
import re
import sys
import zipfile
import xml.etree.ElementTree as ET

NS = {'m': 'http://schemas.openxmlformats.org/spreadsheetml/2006/main',
      'r': 'http://schemas.openxmlformats.org/officeDocument/2006/relationships'}
RELNS = '{http://schemas.openxmlformats.org/package/2006/relationships}'


def col_index(ref):
    letters = re.match(r'[A-Z]+', ref).group(0)
    n = 0
    for ch in letters:
        n = n * 26 + ord(ch) - 64
    return n - 1


def read_workbook(path):
    z = zipfile.ZipFile(path)
    shared = []
    if 'xl/sharedStrings.xml' in z.namelist():
        for si in ET.fromstring(z.read('xl/sharedStrings.xml')).findall('m:si', NS):
            shared.append(''.join(t.text or '' for t in si.iter('{%s}t' % NS['m'])))
    wb = ET.fromstring(z.read('xl/workbook.xml'))
    rels = {r.get('Id'): r.get('Target') for r in ET.fromstring(z.read('xl/_rels/workbook.xml.rels')).iter(RELNS + 'Relationship')}
    sheets = []
    for s in wb.find('m:sheets', NS).findall('m:sheet', NS):
        target = rels[s.get('{%s}id' % NS['r'])].lstrip('/')
        if not target.startswith('xl/'):
            target = 'xl/' + target
        rows = []
        for row in ET.fromstring(z.read(target)).iter('{%s}row' % NS['m']):
            cells = {}
            for c in row.findall('m:c', NS):
                t = c.get('t')
                v = c.find('m:v', NS)
                if t == 's' and v is not None:
                    val = shared[int(v.text)]
                elif t == 'inlineStr':
                    val = ''.join(x.text or '' for x in c.iter('{%s}t' % NS['m']))
                else:
                    val = v.text if v is not None else ''
                cells[col_index(c.get('r'))] = (val or '').strip()
            if cells:
                width = max(cells) + 1
                rows.append([cells.get(i, '') for i in range(width)])
            else:
                rows.append([])
        sheets.append((s.get('name'), rows))
    return sheets


def clean(s):
    return re.sub(r'\s+', ' ', s).strip()


UNIT_RE = re.compile(r'\(([^()]*)\)\s*$')


def split_unit(header):
    """'Unit value ($/t)' -> ('Unit value', '$/t'); 'Production' -> ('Production', '')."""
    h = clean(header)
    h = re.sub(r'[\d,]+$', '', h).strip()  # trailing footnote numbers: 'Imports2' -> 'Imports'
    m = UNIT_RE.search(h)
    if m:
        return clean(h[:m.start()]), clean(m.group(1))
    return h, ''


def number(s):
    s = s.replace(',', '').strip()
    try:
        v = float(s)
    except ValueError:
        return None
    return v if v == v and abs(v) != float('inf') else None


def emit(series, file, commodity, sheet, units_note, country, year, header, raw):
    stat, unit = split_unit(header)
    v = number(raw)
    text = clean(raw)
    if v is None and text == '--':  # "--, Zero." in every legend that uses it
        v = 0.0
    print(json.dumps({
        'series': series, 'file': file, 'commodity': commodity, 'sheet': sheet,
        'units_note': units_note, 'country': country, 'year': year, 'statistic': stat,
        'unit': unit, 'header': clean(header), 'value': v,
        'value_text': '' if number(raw) is not None else text,
    }, ensure_ascii=False, separators=(',', ':')))


def commodity_of(title_rows, sheet):
    """'COPPER STATISTICS1' -> 'Copper'; 'COPPER: WORLD MINE PRODUCTION, BY COUNTRY1, 2' -> 'Copper'."""
    first = next((clean(c) for r in title_rows for c in r if re.search(r'[A-Za-z]', c) and 'GEOLOGICAL SURVEY' not in c.upper() and not clean(c).startswith(('[', '(', 'Last modification'))), sheet)
    name = re.split(r':| STATISTICS', first, maxsplit=1)[0]
    name = re.sub(r'[\d,\s]+$', '', name).strip()
    return name[:1].upper() + name[1:].lower()


def units_note_of(title_rows):
    """The units line of the title block: '[All values are in metric tons ...]' (DS140) or
    '(Metric tons, lead content)' (DS896)."""
    for r in title_rows:
        for c in r:
            c = clean(c)
            if c.startswith('[') or (c.startswith('(') and c.endswith(')')):
                return re.sub(r'\d+$', '', c.strip('[]()')).strip()
    return ''


def main():
    path, series, file = sys.argv[1], sys.argv[2], sys.argv[3]
    out = 0
    sheets = []
    for sheet, rows in read_workbook(path):
        hdr_i = next((i for i, r in enumerate(rows)
                      if r and clean(r[0]).lower() in ('year', 'country')), None)
        if hdr_i is None:
            continue
        layout = clean(rows[hdr_i][0]).lower()
        title_rows = rows[:hdr_i]
        title = ' '.join(clean(c) for r in title_rows for c in r if clean(c))
        units_note = units_note_of(title_rows)
        commodity = commodity_of(title_rows, sheet)
        modified = next((clean(c).split(':', 1)[1].strip() for r in title_rows for c in r
                         if clean(c).lower().startswith('last modification')), '')
        header = rows[hdr_i]
        first = hdr_i + 1
        n = 0
        footnotes = []
        if layout == 'year':
            # DS140: a row per year, a column per statistic. A header can spill onto a second
            # row (a unit under its statistic): a row under it with text and no numbers and no
            # year is folded in.
            if first < len(rows) and rows[first] and not re.fullmatch(r'\d{4}', clean(rows[first][0])):
                if any(clean(c) for c in rows[first][1:]) and not any(number(c) is not None for c in rows[first][1:]):
                    extra = rows[first]
                    header = [clean(a + ' ' + (extra[i] if i < len(extra) else '')) for i, a in enumerate(header)]
                    first += 1
            for r in rows[first:]:
                m = re.fullmatch(r'(\d{4})(?:\.0)?', clean(r[0])) if r else None
                if not m:
                    text = ' '.join(clean(c) for c in r if clean(c))
                    if text:
                        footnotes.append(text)
                    continue
                for i in range(1, len(header)):
                    if clean(header[i]):
                        emit(series, file, commodity, sheet, units_note, '', int(m.group(1)), header[i], r[i] if i < len(r) else '')
                        n += 1
        else:
            # DS896: a row per country (and production type), a column per year. Columns between
            # the country and the first year are labels - the type of production - and become
            # the statistic; a sheet without one takes the sheet name.
            years = {i: int(clean(h)[:4]) for i, h in enumerate(header) if re.fullmatch(r'\d{4}(\.0)?', clean(h))}
            labels = [i for i in range(1, min(years) if years else 1)]
            for r in rows[first:]:
                if not r or not clean(r[0]):
                    continue
                if not any(number(r[i]) is not None or clean(r[i]) in ('--', 'XX', 'NA', 'W')
                           for i in years if i < len(r)):
                    footnotes.append(' '.join(clean(c) for c in r if clean(c)))
                    continue
                stat = ' '.join(clean(r[i]) for i in labels if i < len(r) and clean(r[i])) or sheet
                for i, y in years.items():
                    emit(series, file, commodity, sheet, units_note, re.sub(r'[\d,]+$', '', clean(r[0])).strip(), y, stat, r[i] if i < len(r) else '')
                    n += 1
        out += n
        sheets.append({'sheet': sheet, 'commodity': commodity, 'title': title, 'units_note': units_note,
                       'last_modification': modified, 'rows': n, 'footnotes': footnotes[:500]})
    print(json.dumps({'file': path, 'rows': out, 'sheets': sheets}, ensure_ascii=False), file=sys.stderr)


if __name__ == '__main__':
    main()
