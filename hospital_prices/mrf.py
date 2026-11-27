#!/usr/bin/env python3
"""Parse one hospital price transparency machine-readable file (45 CFR 180.50) into tall rows.

    mrf.py members <file>
        One line per loadable member: the empty string for a plain file, the member path for
        a zip. Prints nothing for a zip of nothing loadable.

    mrf.py parse <file> <member> <file_id> <meta.json>
        Writes hospital_prices_charges rows to stdout as TabSeparated, in the column order of
        COLUMNS, and the file's own header - hospital name, version, licence, attestation - to
        <meta.json>. Exit 0 with format 'unsupported' in the metadata for a file that is not one
        of the CMS templates; exit non-zero only for a bug or an unreadable file.

Three layouts, two schema versions (2.x and 3.0), and every one of them as hospitals actually
write it rather than as the templates do: headers with stray spaces ('code |1', 'standard_charge
| gross'), typos ('billling class'), columns of their own ('location_internal'), reordered
columns, leftover template brackets ('[payer_AETNA ]'), v2 and v3 keys side by side in one JSON
document, numbers with '$' and thousands separators, UTF-8 with and without a BOM, cp1252, and
UTF-16 from Excel. The rules:

- A column is recognised by its normalised name - lower case, the spaces around '|' removed, the
  remaining runs of spaces turned into '_' - so position never matters.
- Nothing is dropped. A column that is not a CMS one goes into `extra` under its original header;
  a number that does not parse is NULL in its column and its text goes into `extra` under the
  column's own name; a JSON key we do not know goes into `extra` as JSON.
- One output row per CSV line for the tall layout, one per (line, payer, plan) for the wide one,
  and one per payers_information entry for JSON - which is the tall layout. A line or a charge
  with no payer at all still gives one row with an empty payer, so the gross and cash prices of
  items nobody negotiates are kept.

Only the standard library, so the loader needs nothing installed. JSON documents are up to tens of
gigabytes, so they are never decoded whole: `JsonItems` walks the top-level object and hands each
element of the two big arrays to the C decoder one at a time.
"""
import codecs
import csv
import gzip
import hashlib
import io
import json
import re
import sys
import zipfile
import zlib
from datetime import date, datetime

csv.field_size_limit(2 ** 31 - 1)

PARSER_VERSION = 1

# The order of hospital_prices_charges as the loader inserts it (an explicit column list).
COLUMNS = [
    'file_id', 'hospital_name', 'state', 'last_updated_on', 'line', 'record_type',
    'description', 'code', 'code_type', 'codes', 'modifiers', 'setting', 'billing_class',
    'drug_unit', 'drug_type', 'gross_charge', 'discounted_cash', 'minimum', 'maximum',
    'payer_name', 'plan_name', 'negotiated_dollar', 'negotiated_percentage',
    'negotiated_algorithm', 'methodology', 'estimated_amount', 'median_amount',
    'percentile_10', 'percentile_90', 'count', 'additional_generic_notes',
    'additional_payer_notes', 'extra',
]

# Which code a row is filed under when it has several. A chargemaster line usually carries its
# internal CDM number and revenue code beside the CPT or DRG, and the CPT or DRG is what anybody
# comparing hospitals looks for; the internal numbers come last.
CODE_PRIORITY = ['CPT', 'HCPCS', 'MS-DRG', 'APR-DRG', 'DRG', 'MS-LTC-DRG', 'R-DRG', 'S-DRG',
                 'APS-DRG', 'AP-DRG', 'TRIS-DRG', 'CDT', 'HIPPS', 'APC', 'EAPG', 'CMG', 'ICD',
                 'NDC', 'RC', 'LOCAL', 'CDM']
CODE_RANK = {t: i for i, t in enumerate(CODE_PRIORITY)}

NULL_TOKENS = {'', 'n/a', 'na', 'null', 'none', '-', '--', 'nan', '#n/a', 'not applicable'}


def _cp1252_fallback(err):
    # A byte sequence that is not UTF-8 is almost always cp1252 from a Windows export - an
    # accented hospital name, a curly quote in a note. Decode just those bytes as cp1252 rather
    # than the whole file, because many files are UTF-8 with one stray byte.
    return err.object[err.start:err.end].decode('cp1252', 'replace'), err.end


codecs.register_error('cp1252fallback', _cp1252_fallback)


# ---------------------------------------------------------------------------------------------
# Opening: containers and encodings
# ---------------------------------------------------------------------------------------------

def sniff(path):
    with open(path, 'rb') as f:
        return f.read(8)


def is_loadable_member(name):
    base = name.rsplit('/', 1)[-1]
    if name.startswith('__MACOSX/') or base.startswith('._') or base.startswith('.'):
        return False
    return not name.endswith('/')


def members(path):
    head = sniff(path)
    if head[:2] != b'PK':
        return ['']
    with zipfile.ZipFile(path) as z:
        names = [i.filename for i in z.infolist() if is_loadable_member(i.filename) and i.file_size > 0]
    # An .xlsx is a zip too: its members are the worksheets that hold the template, or the file
    # itself - to be recorded as unsupported - when none does.
    if is_xlsx(path):
        return xlsx_sheets_with_header(path) or ['']
    return names


def is_xlsx(path):
    if sniff(path)[:2] != b'PK':
        return False
    with zipfile.ZipFile(path) as z:
        return '[Content_Types].xml' in z.namelist() and 'xl/workbook.xml' in z.namelist()


def open_binary(path, member):
    if member:
        z = zipfile.ZipFile(path)
        return z.open(member)
    f = open(path, 'rb')
    if f.read(2) == b'\x1f\x8b':
        f.seek(0)
        return gzip.GzipFile(fileobj=f)
    f.seek(0)
    return f


def open_text(raw):
    """A text stream over a binary one, with the encoding taken from its BOM."""
    buf = io.BufferedReader(raw, 1 << 20) if not isinstance(raw, io.BufferedReader) else raw
    head = buf.peek(4)[:4]
    if head.startswith(codecs.BOM_UTF16_LE) or head.startswith(codecs.BOM_UTF16_BE):
        return io.TextIOWrapper(buf, encoding='utf-16', errors='replace', newline='')
    enc = 'utf-8-sig' if head.startswith(codecs.BOM_UTF8) else 'utf-8'
    return io.TextIOWrapper(buf, encoding=enc, errors='cp1252fallback', newline='')


# ---------------------------------------------------------------------------------------------
# Values
# ---------------------------------------------------------------------------------------------

_num_strip = re.compile(r'[\s$,]')


def to_num(v):
    """(float or None, ok). ok is False when there was text that is not a number."""
    if v is None or v == '':
        return None, True
    if type(v) is str:
        # The common case, a plain number, without the clean-up below.
        try:
            x = float(v)
        except ValueError:
            pass
        else:
            if x == x and x not in (float('inf'), float('-inf')):
                return x, True
            return None, False
    if isinstance(v, bool):
        return None, False
    if isinstance(v, (int, float)):
        return float(v), True
    s = str(v).strip()
    if s.lower() in NULL_TOKENS:
        return None, True
    t = _num_strip.sub('', s)
    neg = False
    if t.startswith('(') and t.endswith(')'):
        neg, t = True, t[1:-1]
    if t.endswith('%'):
        t = t[:-1]
    try:
        x = float(t)
    except ValueError:
        return None, False
    if x != x or x in (float('inf'), float('-inf')):
        return None, False
    return (-x if neg else x), True


def to_text(v):
    if v is None:
        return ''
    if isinstance(v, str):
        s = v.strip()
        return '' if s.lower() in ('null', 'none') else s
    if isinstance(v, bool):
        return 'true' if v else 'false'
    if isinstance(v, (int, float)):
        return repr(v) if isinstance(v, float) else str(v)
    return json.dumps(v, ensure_ascii=False, separators=(',', ':'))


_date_formats = ('%Y-%m-%d', '%m/%d/%Y', '%m/%d/%y', '%m-%d-%Y', '%Y/%m/%d', '%Y%m%d',
                 '%m.%d.%Y', '%B %d, %Y', '%b %d, %Y', '%d-%b-%Y', '%d-%b-%y')


def to_date(v):
    s = to_text(v)
    if not s:
        return None
    if re.match(r'^\d{5}(\.0+)?$', s) and 36526 <= float(s) <= 73051:
        # An Excel serial day number, from a workbook or a CSV saved out of one.
        return date.fromordinal(date(1899, 12, 30).toordinal() + int(float(s)))
    s = s.split('T')[0].split(' ')[0] if re.match(r'^\d{4}-\d{2}-\d{2}[T ]', s) else s
    for fmt in _date_formats:
        try:
            d = datetime.strptime(s, fmt).date()
        except ValueError:
            continue
        if date(2000, 1, 1) <= d <= date(2100, 1, 1):
            return d
    return None


# ---------------------------------------------------------------------------------------------
# TabSeparated output
# ---------------------------------------------------------------------------------------------

_tsv_tr = str.maketrans({'\\': '\\\\', '\t': '\\t', '\n': '\\n', '\r': '\\r', '\0': '\\0'})
# Inside an Array or Map literal: ClickHouse's TSV reader hands the field to the type's own
# parser without unescaping it first, so the literal is escaped once, for itself, and tab and
# newline are written as \t and \n by the same pass (see the loader traps on repology).
_lit_tr = str.maketrans({'\\': '\\\\', "'": "\\'", '\t': '\\t', '\n': '\\n', '\r': '\\r', '\0': '\\0'})


def tsv(s):
    return s.translate(_tsv_tr)


def lit(s):
    return "'" + s.translate(_lit_tr) + "'"


def num_out(x):
    if x is None:
        return '\\N'
    if x == int(x) and abs(x) < 1e15:
        return str(int(x))
    return repr(x)


def map_out(pairs):
    return '{' + ','.join(lit(k) + ':' + lit(v) for k, v in pairs) + '}'


class Writer:
    def __init__(self, out, file_id, hospital_name, state, last_updated):
        self.out = out
        self.fixed = '\t'.join([str(file_id), tsv(hospital_name), tsv(state),
                                last_updated.isoformat() if last_updated else '1970-01-01'])
        self.rows = 0
        self.payers = set()
        self.buf = []

    def row(self, line, record_type, description, codes, modifiers, setting, billing_class,
            drug_unit, drug_type, gross, cash, minimum, maximum, payer, plan, dollar, pct, algo,
            methodology, estimated, median, p10, p90, count, generic_notes, payer_notes, extra):
        code, code_type = primary_code(codes)
        self.buf.append('\t'.join([
            self.fixed, str(line), record_type, tsv(description), tsv(code), tsv(code_type),
            map_out(codes), tsv(modifiers), tsv(setting), tsv(billing_class), num_out(drug_unit),
            tsv(drug_type), num_out(gross), num_out(cash), num_out(minimum), num_out(maximum),
            tsv(payer), tsv(plan), num_out(dollar), num_out(pct), tsv(algo), tsv(methodology),
            num_out(estimated), num_out(median), num_out(p10), num_out(p90), tsv(count),
            tsv(generic_notes), tsv(payer_notes), map_out(extra)]))
        self.rows += 1
        if payer or plan:
            self.payers.add((payer, plan))
        if len(self.buf) >= 4096:
            self.flush()

    def flush(self):
        if self.buf:
            self.out.write('\n'.join(self.buf))
            self.out.write('\n')
            self.buf = []


def primary_code(codes):
    best = None
    for t, c in codes:
        r = CODE_RANK.get(t, len(CODE_PRIORITY) - 0.5)
        if best is None or r < best[0]:
            best = (r, c, t)
    return (best[1], best[2]) if best else ('', '')


_code_type_cache = {}


def norm_code_type(t):
    if type(t) is str:
        r = _code_type_cache.get(t)
        if r is None:
            r = _code_type_cache[t] = _norm_code_type(t)
        return r
    return _norm_code_type(t)


def _norm_code_type(t):
    t = to_text(t).upper().replace('_', '-').replace(' ', '')
    return {'MSDRG': 'MS-DRG', 'APRDRG': 'APR-DRG', 'CPT4': 'CPT', 'CPT®': 'CPT',
            'HCPCSII': 'HCPCS', 'REVCODE': 'RC', 'REV': 'RC', 'REVENUECODE': 'RC'}.get(t, t)


# ---------------------------------------------------------------------------------------------
# File header (the general data elements)
# ---------------------------------------------------------------------------------------------

def split_multi(v):
    """location_name and hospital_address are lists in JSON and '|'-joined in CSV."""
    if v is None:
        return []
    if isinstance(v, list):
        return [to_text(x) for x in v if to_text(x)]
    return [s.strip() for s in to_text(v).split('|') if s.strip()]


def new_meta(fmt):
    return {
        'parser_version': PARSER_VERSION, 'format': fmt, 'version': '', 'hospital_name': '',
        'last_updated_on': None, 'last_updated_on_raw': '', 'location_names': [], 'addresses': [],
        'license_number': '', 'license_state': '', 'type_2_npis': [], 'attestation': '',
        'confirm_attestation': '', 'attester_name': '', 'general_contract_provisions': '',
        'header_extra': {}, 'rows': 0, 'items': 0, 'payer_plans': 0, 'error': '',
    }


def norm_key(h):
    h = h.replace('﻿', '').strip().lower()
    h = re.sub(r'\s*\|\s*', '|', h)
    return re.sub(r'\s+', '_', h)


def csv_header_meta(keys, values, meta):
    for i, k in enumerate(keys):
        v = values[i].strip() if i < len(values) else ''
        nk = norm_key(k)
        if not nk and not v:
            continue
        if nk == 'hospital_name':
            meta['hospital_name'] = v
        elif nk == 'last_updated_on':
            meta['last_updated_on_raw'] = v
        elif nk == 'version':
            meta['version'] = v
        elif nk in ('location_name', 'hospital_location'):
            meta['location_names'] = split_multi(v)
        elif nk == 'hospital_address':
            meta['addresses'] = split_multi(v)
        elif nk.startswith('license_number'):
            meta['license_number'] = v
            st = nk.split('|', 1)[1] if '|' in nk else ''
            meta['license_state'] = st.strip('[]').upper()
        elif nk == 'type_2_npi':
            meta['type_2_npis'] = split_multi(v)
        elif nk.startswith('to_the_best_of_its_knowledge'):
            meta['attestation'] = k.strip()
            meta['confirm_attestation'] = v
        elif nk == 'attester_name':
            meta['attester_name'] = v
        elif nk == 'general_contract_provisions':
            meta['general_contract_provisions'] = v
        elif nk == 'financial_aid_policy':
            meta['header_extra']['financial_aid_policy'] = v
        elif k.strip() or v:
            meta['header_extra'][k.strip() or f'column_{i + 1}'] = v
    # A 2.x file names the column hospital_location; and some 3.0 files put the attestation text
    # in the value row, others put TRUE under it. Either way the text is the attestation.
    if meta['confirm_attestation'] and len(meta['confirm_attestation']) > 40 and not meta['attestation']:
        meta['attestation'], meta['confirm_attestation'] = meta['confirm_attestation'], ''


def json_header_meta(top, meta):
    for k, v in top.items():
        if k == 'hospital_name':
            meta['hospital_name'] = to_text(v)
        elif k == 'last_updated_on':
            meta['last_updated_on_raw'] = to_text(v)
        elif k == 'version':
            meta['version'] = to_text(v)
        elif k in ('location_name', 'hospital_location'):
            meta['location_names'] = meta['location_names'] or split_multi(v)
        elif k == 'hospital_address':
            meta['addresses'] = split_multi(v)
        elif k == 'license_information' and isinstance(v, dict):
            meta['license_number'] = to_text(v.get('license_number'))
            meta['license_state'] = to_text(v.get('state')).upper()
        elif k == 'license_information' and isinstance(v, list) and v and isinstance(v[0], dict):
            meta['license_number'] = '|'.join(to_text(x.get('license_number')) for x in v)
            meta['license_state'] = to_text(v[0].get('state')).upper()
        elif k == 'type_2_npi':
            meta['type_2_npis'] = split_multi(v)
        elif k in ('attestation', 'affirmation') and isinstance(v, dict):
            if not meta['attestation'] or k == 'attestation':
                meta['attestation'] = to_text(v.get(k))
                meta['confirm_attestation'] = to_text(v.get('confirm_' + k))
                meta['attester_name'] = to_text(v.get('attester_name')) or meta['attester_name']
        elif k == 'attester_name':
            meta['attester_name'] = meta['attester_name'] or to_text(v)
        elif k == 'general_contract_provisions':
            meta['general_contract_provisions'] = to_text(v)
        else:
            meta['header_extra'][k] = to_text(v)


def finish_meta(meta):
    d = to_date(meta['last_updated_on_raw'])
    meta['last_updated_on'] = d.isoformat() if d else None


# ---------------------------------------------------------------------------------------------
# CSV
# ---------------------------------------------------------------------------------------------

# Tall-layout columns, by normalised header. 'billing_class' is a 2.0 column that 3.0 dropped and
# many files still carry.
TALL = {
    'description': 'description', 'modifiers': 'modifiers', 'setting': 'setting',
    'billing_class': 'billing_class', 'drug_unit_of_measurement': 'drug_unit',
    'drug_type_of_measurement': 'drug_type', 'standard_charge|gross': 'gross',
    'standard_charge|discounted_cash': 'cash', 'standard_charge|min': 'minimum',
    'standard_charge|max': 'maximum', 'payer_name': 'payer', 'plan_name': 'plan',
    'standard_charge|negotiated_dollar': 'dollar', 'standard_charge|negotiated_percentage': 'pct',
    'standard_charge|negotiated_algorithm': 'algo', 'standard_charge|methodology': 'methodology',
    'estimated_amount': 'estimated', 'median_amount': 'median', '10th_percentile': 'p10',
    '90th_percentile': 'p90', 'count': 'count', 'additional_generic_notes': 'generic_notes',
    'additional_payer_notes': 'payer_notes',
    # Misspellings and paraphrases common enough to have a name of their own (each in several
    # hospitals' files of 2026-11). Anything rarer stays in `extra` under its own header.
    'billling_class': 'billing_class', 'additional_payer_specific_notes': 'payer_notes',
    'standard_charge|discounted_cash_price': 'cash', 'standard_charge|gross_charge': 'gross',
}
NUMERIC = {'drug_unit', 'gross', 'cash', 'minimum', 'maximum', 'dollar', 'pct', 'estimated',
           'median', 'p10', 'p90'}
# Wide-layout payer columns: <prefix>|<payer>|<plan>[|<suffix>].
WIDE_SUFFIX = {'negotiated_dollar': 'dollar', 'negotiated_percentage': 'pct',
               'negotiated_algorithm': 'algo', 'methodology': 'methodology'}
WIDE_PREFIX = {'estimated_amount': 'estimated', 'median_amount': 'median',
               '10th_percentile': 'p10', '90th_percentile': 'p90', 'count': 'count',
               'additional_payer_notes': 'payer_notes'}
_code_re = re.compile(r'^code\|?(\d+)(\|type)?$')


def strip_brackets(s):
    s = s.strip()
    if s.startswith('[') and s.endswith(']'):
        s = s[1:-1].strip()
    return s


def classify_csv_columns(header):
    """-> (base, codes, wide, extra) where each maps a column index to its meaning."""
    base, codes, wide, extra = {}, {}, {}, {}
    for i, h in enumerate(header):
        nk = norm_key(h)
        m = _code_re.match(nk)
        if m:
            codes.setdefault(int(m.group(1)), [None, None])[1 if m.group(2) else 0] = i
            continue
        if nk in TALL:
            base.setdefault(TALL[nk], i)
            continue
        parts = [p for p in re.split(r'\s*\|\s*', h.strip())]
        p0 = norm_key(parts[0]) if parts else ''
        if p0 == 'standard_charge' and len(parts) >= 3 and norm_key(parts[-1]) in WIDE_SUFFIX:
            mid = parts[1:-1]
            field = WIDE_SUFFIX[norm_key(parts[-1])]
        elif p0 in WIDE_PREFIX and len(parts) >= 2:
            mid = parts[1:]
            field = WIDE_PREFIX[p0]
        else:
            if h.strip():
                extra[i] = h.strip()
            continue
        payer = strip_brackets(mid[0])
        plan = strip_brackets('|'.join(mid[1:])) if len(mid) > 1 else ''
        wide.setdefault((payer, plan), {})[field] = i
    code_cols = [(v[0], v[1]) for k, v in sorted(codes.items()) if v[0] is not None]
    return base, code_cols, wide, extra


def find_header(rows):
    for n, r in enumerate(rows):
        keys = {norm_key(c) for c in r}
        if 'description' in keys and any(k.startswith('code|') or k.startswith('standard_charge') for k in keys):
            return n
    return None


def csv_rows(text, delim):
    reader = csv.reader(text, delimiter=delim)
    for r in reader:
        yield reader.line_num, r


def parse_rows(rows, w_factory, meta, layout='csv'):
    """The CSV templates, from any source of (line number, list of cells): a CSV reader or a
    worksheet of an Excel workbook."""
    pre = []
    for _, r in rows:
        pre.append(r)
        if find_header([r]) is not None or len(pre) >= 6:
            break
    h = find_header(pre)
    if h is None:
        meta['format'] = 'unsupported'
        meta['error'] = 'no CMS template header row in the first six lines'
        return None
    if h >= 2:
        csv_header_meta(pre[h - 2], pre[h - 1], meta)
    finish_meta(meta)
    header = pre[h]
    base, code_cols, wide, extra_cols = classify_csv_columns(header)
    meta['format'] = layout + ('_wide' if wide else '_tall')
    w = w_factory(meta)
    nheader = len(header)
    groups = [(k, list(v.items()), list(v.values())) for k, v in sorted(wide.items())]
    base_cols = [(k, i, k in NUMERIC) for k, i in base.items()]
    extra_items = list(extra_cols.items())

    def get(r, i):
        return r[i] if i is not None and i < len(r) else ''

    for line, r in rows:
        if not r or (len(r) == 1 and not r[0].strip()):
            continue
        if len(r) < nheader:
            r = r + [''] * (nheader - len(r))
        extra = []
        vals = {}
        for k, i, numeric in base_cols:
            v = r[i]
            if numeric:
                x, ok = to_num(v)
                if not ok:
                    extra.append((header[i].strip(), v.strip()))
                vals[k] = x
            else:
                vals[k] = v.strip()
        codes = []
        for ci, ti in code_cols:
            c = r[ci].strip()
            if c:
                codes.append((norm_code_type(get(r, ti)), c))
        for i, name in extra_items:
            v = r[i]
            if v and v.strip():
                extra.append((name, v.strip()))
        if len(r) > nheader:
            for j in range(nheader, len(r)):
                if r[j].strip():
                    extra.append((f'column_{j + 1}', r[j].strip()))
        common = (line, 'charge', vals.get('description', ''), codes, vals.get('modifiers', ''),
                  vals.get('setting', '').lower(), vals.get('billing_class', ''),
                  vals.get('drug_unit'), vals.get('drug_type', ''), vals.get('gross'),
                  vals.get('cash'), vals.get('minimum'), vals.get('maximum'))
        if not groups:
            w.row(*common, vals.get('payer', ''), vals.get('plan', ''), vals.get('dollar'),
                  vals.get('pct'), vals.get('algo', ''), vals.get('methodology', '').lower(),
                  vals.get('estimated'), vals.get('median'), vals.get('p10'), vals.get('p90'),
                  vals.get('count', ''), vals.get('generic_notes', ''), vals.get('payer_notes', ''),
                  extra)
            continue
        emitted = False
        for (payer, plan), cols, idx in groups:
            # Most cells of a wide file are empty - a hospital lists every plan it has a
            # contract with on every line - so rule a group out before looking at it properly.
            if not any(r[i] for i in idx):
                continue
            g = {}
            any_value = False
            gextra = list(extra)
            for field, i in cols:
                v = r[i].strip()
                if v:
                    any_value = True
                if field in NUMERIC:
                    x, ok = to_num(v)
                    if not ok:
                        gextra.append((header[i].strip(), v))
                    g[field] = x
                else:
                    g[field] = v
            if not any_value:
                continue
            emitted = True
            w.row(*common, payer, plan, g.get('dollar'), g.get('pct'), g.get('algo', ''),
                  g.get('methodology', '').lower(), g.get('estimated'), g.get('median'),
                  g.get('p10'), g.get('p90'), g.get('count', ''), vals.get('generic_notes', ''),
                  g.get('payer_notes', ''), gextra)
        if not emitted:
            w.row(*common, '', '', None, None, '', '', None, None, None, None, '',
                  vals.get('generic_notes', ''), '', extra)
    return w


# ---------------------------------------------------------------------------------------------
# Excel workbooks
# ---------------------------------------------------------------------------------------------
#
# Not a CMS format - the rule asks for CSV or JSON - and still about one file in twenty-five:
# the CSV template saved from Excel as a workbook. Read with the standard library: a worksheet is
# XML in a zip, the strings are in a shared table, and a sheet that does not hold the template's
# header (a cover sheet, a README) is not a member.

XLSX_NS = '{http://schemas.openxmlformats.org/spreadsheetml/2006/main}'
XLSX_REL = '{http://schemas.openxmlformats.org/officeDocument/2006/relationships}'


def _col_index(ref):
    n = 0
    for ch in ref:
        if 'A' <= ch <= 'Z':
            n = n * 26 + ord(ch) - 64
        else:
            break
    return n - 1


def xlsx_sheets(z):
    """Worksheet paths in workbook order."""
    import xml.etree.ElementTree as ET
    names = set(z.namelist())
    try:
        wb = ET.fromstring(z.read('xl/workbook.xml'))
        rels = ET.fromstring(z.read('xl/_rels/workbook.xml.rels'))
    except KeyError:
        return sorted(n for n in names if n.startswith('xl/worksheets/') and n.endswith('.xml'))
    target = {r.get('Id'): r.get('Target') for r in rels}
    out = []
    for s in wb.iter(XLSX_NS + 'sheet'):
        t = target.get(s.get(XLSX_REL + 'id'), '')
        t = t.lstrip('/')
        p = t if t.startswith('xl/') else 'xl/' + t
        if p in names:
            out.append(p)
    return out


def xlsx_shared_strings(z):
    import xml.etree.ElementTree as ET
    try:
        f = z.open('xl/sharedStrings.xml')
    except KeyError:
        return []
    out = []
    for ev, el in ET.iterparse(f, events=('end',)):
        if el.tag == XLSX_NS + 'si':
            out.append(''.join(t.text or '' for t in el.iter(XLSX_NS + 't')))
            el.clear()
    return out


def xlsx_rows(z, sheet, strings):
    """(row number, list of cell texts) for one worksheet, streamed."""
    import xml.etree.ElementTree as ET
    parent = None
    for ev, el in ET.iterparse(z.open(sheet), events=('start', 'end')):
        if ev == 'start':
            if el.tag == XLSX_NS + 'sheetData':
                parent = el
            continue
        if el.tag != XLSX_NS + 'row':
            continue
        cells = {}
        for c in el.iter(XLSX_NS + 'c'):
            t = c.get('t')
            if t == 'inlineStr':
                v = ''.join(x.text or '' for x in c.iter(XLSX_NS + 't'))
            else:
                ve = c.find(XLSX_NS + 'v')
                v = ve.text if ve is not None and ve.text is not None else ''
                if t == 's' and v:
                    v = strings[int(v)]
                elif t == 'b':
                    v = 'TRUE' if v == '1' else 'FALSE'
            ref = c.get('r')
            cells[_col_index(ref) if ref else len(cells)] = v
        n = int(el.get('r') or 0)
        # Cleared rows stay children of sheetData, which grows by one element a row; take each
        # one out as it is done with, so a million-row sheet is read in constant memory.
        el.clear()
        if parent is not None:
            parent.remove(el)
        if cells:
            width = max(cells) + 1
            yield n, [cells.get(i, '') for i in range(width)]
        else:
            yield n, []


def xlsx_sheets_with_header(path):
    with zipfile.ZipFile(path) as z:
        strings = None
        out = []
        for s in xlsx_sheets(z):
            if strings is None:
                strings = xlsx_shared_strings(z)
            first = []
            for _, r in xlsx_rows(z, s, strings):
                first.append(r)
                if len(first) >= 6:
                    break
            if find_header(first) is not None:
                out.append(s)
        return out


# ---------------------------------------------------------------------------------------------
# JSON
# ---------------------------------------------------------------------------------------------

class JsonItems:
    """Streams a top-level JSON object.

    Yields ('item', key, element) for every element of the arrays named in `streamed`, and
    ('field', key, value) for every other top-level member, in document order. The document can be
    any size; memory is bounded by the largest single element.
    """

    def __init__(self, text, streamed=('standard_charge_information', 'modifier_information')):
        self.f = text
        self.buf = ''
        self.pos = 0
        self.eof = False
        self.dec = json.JSONDecoder()
        self.streamed = set(streamed)

    def _fill(self, need=1):
        while len(self.buf) - self.pos < need and not self.eof:
            chunk = self.f.read(1 << 22)
            if not chunk:
                self.eof = True
                break
            self.buf = self.buf[self.pos:] + chunk
            self.pos = 0

    def _ws(self):
        while True:
            self._fill()
            n = len(self.buf)
            while self.pos < n and self.buf[self.pos] in ' \t\r\n':
                self.pos += 1
            if self.pos < n or self.eof:
                return

    def _peek(self):
        self._ws()
        return self.buf[self.pos] if self.pos < len(self.buf) else ''

    def _expect(self, ch):
        c = self._peek()
        if c != ch:
            raise ValueError(f'expected {ch!r} at offset ~{self.pos}, found {c!r}')
        self.pos += 1

    def _value(self):
        self._ws()
        while True:
            try:
                v, end = self.dec.raw_decode(self.buf, self.pos)
            except json.JSONDecodeError:
                if self.eof:
                    raise
                # The value runs past what is buffered: read more and try again. Growing the
                # buffer geometrically keeps a long element from costing quadratic time.
                have = len(self.buf) - self.pos
                self._fill(max(have * 2, 1 << 22))
                continue
            # A number at the very end of the buffer may continue in the next chunk.
            if end == len(self.buf) and not self.eof:
                self._fill(len(self.buf) - self.pos + (1 << 16))
                continue
            self.pos = end
            return v

    def __iter__(self):
        self._expect('{')
        if self._peek() == '}':
            return
        while True:
            key = self._value()
            self._expect(':')
            if key in self.streamed and self._peek() == '[':
                self.pos += 1
                if self._peek() == ']':
                    self.pos += 1
                else:
                    while True:
                        yield 'item', key, self._value()
                        c = self._peek()
                        self.pos += 1
                        if c == ']':
                            break
                        if c != ',':
                            raise ValueError(f'expected , or ] in {key}, found {c!r}')
            else:
                yield 'field', key, self._value()
            c = self._peek()
            self.pos += 1
            if c == '}':
                return
            if c != ',':
                raise ValueError(f'expected , or }} after {key}, found {c!r}')


KNOWN_ITEM = {'description', 'code_information', 'drug_information', 'standard_charges'}
KNOWN_CHARGE = {'setting', 'gross_charge', 'discounted_cash', 'minimum', 'maximum',
                'modifier_code', 'modifiers','additional_generic_notes', 'payers_information', 'billing_class'}
KNOWN_PAYER = {'payer_name', 'plan_name', 'standard_charge_dollar', 'standard_charge_percentage',
               'standard_charge_algorithm', 'methodology', 'estimated_amount', 'median_amount',
               '10th_percentile', '90th_percentile', 'count', 'additional_payer_notes'}


def _num_field(d, key, extra):
    x, ok = to_num(d.get(key))
    if not ok:
        extra.append((key, to_text(d.get(key))))
    return x


def json_charge_rows(w, idx, item):
    if not isinstance(item, dict):
        w.row(idx, 'charge', '', [], '', '', '', None, '', None, None, None, None, '', '', None,
              None, '', '', None, None, None, None, '', '', '', [('item', to_text(item))])
        return
    item_extra = [(k, to_text(v)) for k, v in item.items() if k not in KNOWN_ITEM]
    codes = []
    for c in item.get('code_information') or []:
        if isinstance(c, dict) and to_text(c.get('code')):
            codes.append((norm_code_type(c.get('type')), to_text(c.get('code'))))
    drug = item.get('drug_information') if isinstance(item.get('drug_information'), dict) else {}
    drug_extra = []
    drug_unit = _num_field(drug, 'unit', drug_extra) if drug else None
    drug_extra = [('drug_information.unit', v) for _, v in drug_extra]
    desc = to_text(item.get('description'))
    charges = item.get('standard_charges') or [{}]
    for sc in charges:
        if not isinstance(sc, dict):
            sc = {'_': sc}
        extra = item_extra + drug_extra + [(k, to_text(v)) for k, v in sc.items() if k not in KNOWN_CHARGE]
        gross = _num_field(sc, 'gross_charge', extra)
        cash = _num_field(sc, 'discounted_cash', extra)
        mn = _num_field(sc, 'minimum', extra)
        mx = _num_field(sc, 'maximum', extra)
        # 'modifiers' is the CSV template's name for it, and some JSON files use that instead.
        mods = sc.get('modifier_code', sc.get('modifiers'))
        mods = '|'.join(to_text(m) for m in mods) if isinstance(mods, list) else to_text(mods)
        common = (idx, 'charge', desc, codes, mods, to_text(sc.get('setting')).lower(),
                  to_text(sc.get('billing_class')), drug_unit, to_text(drug.get('type')),
                  gross, cash, mn, mx)
        payers = sc.get('payers_information') or []
        if not payers:
            w.row(*common, '', '', None, None, '', '', None, None, None, None, '',
                  to_text(sc.get('additional_generic_notes')), '', extra)
            continue
        for p in payers:
            if not isinstance(p, dict):
                p = {'_': p}
            pextra = extra + [(k, to_text(v)) for k, v in p.items() if k not in KNOWN_PAYER]
            w.row(*common, to_text(p.get('payer_name')), to_text(p.get('plan_name')),
                  _num_field(p, 'standard_charge_dollar', pextra),
                  _num_field(p, 'standard_charge_percentage', pextra),
                  to_text(p.get('standard_charge_algorithm')), to_text(p.get('methodology')).lower(),
                  _num_field(p, 'estimated_amount', pextra), _num_field(p, 'median_amount', pextra),
                  _num_field(p, '10th_percentile', pextra), _num_field(p, '90th_percentile', pextra),
                  to_text(p.get('count')), to_text(sc.get('additional_generic_notes')),
                  to_text(p.get('additional_payer_notes')), pextra)


def json_modifier_rows(w, idx, m):
    """modifier_information: how a modifier changes what a payer pays. One row per payer and plan,
    record_type 'modifier', the modifier code in `modifiers` and the payer's description of the
    adjustment in `additional_payer_notes`."""
    if not isinstance(m, dict):
        return
    extra = [(k, to_text(v)) for k, v in m.items()
             if k not in ('description', 'code', 'modifier_payer_information', 'setting')]
    common = (idx, 'modifier', to_text(m.get('description')), [], to_text(m.get('code')),
              to_text(m.get('setting')).lower(), '', None, '', None, None, None, None)
    payers = m.get('modifier_payer_information') or [{}]
    for p in payers:
        if not isinstance(p, dict):
            p = {'_': p}
        pextra = extra + [(k, to_text(v)) for k, v in p.items() if k not in ('payer_name', 'plan_name', 'description')]
        w.row(*common, to_text(p.get('payer_name')), to_text(p.get('plan_name')), None, None, '',
              '', None, None, None, None, '', '', to_text(p.get('description')), pextra)


HEADER_CRITICAL = ('hospital_name', 'last_updated_on', 'license_information')


def parse_json(path, member, w_factory, meta):
    """One pass, unless the header is written after the charges.

    Every row carries the hospital's name, state and date, so they have to be known before the
    first row is written. The template puts them first and nearly every file follows it; for one
    that does not, the document is read once for its top-level fields alone and then again for
    its rows. Fields that come after the arrays and are not on rows (general_contract_provisions,
    say) are picked up by the same pass that writes the rows.
    """
    meta['format'] = 'json'
    top = {}
    w = None
    restart = False
    counters = {'standard_charge_information': 0, 'modifier_information': 0}
    with open_text(open_binary(path, member)) as t:
        for kind, key, v in JsonItems(t):
            if kind == 'field':
                top[key] = v
                continue
            if w is None:
                if not all(k in top for k in HEADER_CRITICAL):
                    restart = True
                    break
                json_header_meta(top, meta)
                finish_meta(meta)
                w = w_factory(meta)
            counters[key] += 1
            if key == 'standard_charge_information':
                json_charge_rows(w, counters[key], v)
            else:
                json_modifier_rows(w, counters[key], v)
    if restart:
        top = {}
        with open_text(open_binary(path, member)) as t:
            for kind, key, v in JsonItems(t):
                if kind == 'field':
                    top[key] = v
        json_header_meta(top, meta)
        finish_meta(meta)
        w = w_factory(meta)
        with open_text(open_binary(path, member)) as t:
            for kind, key, v in JsonItems(t):
                if kind != 'item':
                    continue
                counters[key] += 1
                if key == 'standard_charge_information':
                    json_charge_rows(w, counters[key], v)
                else:
                    json_modifier_rows(w, counters[key], v)
    else:
        json_header_meta(top, meta)
        finish_meta(meta)
        if w is None:
            # A document with no charges at all: still a file, with its header and no rows.
            w = w_factory(meta)
    meta['items'] = counters['standard_charge_information']
    meta['modifier_items'] = counters['modifier_information']
    return w


# ---------------------------------------------------------------------------------------------

def detect(path, member):
    """-> (kind, detail): ('json', ''), ('csv', delimiter) or ('unsupported', reason)."""
    if is_xlsx(path):
        if member:
            return 'xlsx', ''
        return 'unsupported', 'an Excel workbook with no sheet in the CMS template layout'
    if sniff(path)[:2] == b'PK' and not member:
        return 'unsupported', 'a zip archive with nothing loadable in it'
    with open_text(open_binary(path, member)) as t:
        sample = t.read(1 << 16)
    s = sample.lstrip('﻿ \t\r\n')
    low = s[:200].lower()
    if not s:
        return 'unsupported', 'empty'
    if s[0] == '{':
        return 'json', ''
    if s[0] == '[':
        return 'unsupported', 'a JSON array at the top level, not the CMS object'
    if low.startswith('<!doctype') or low.startswith('<html') or low.startswith('<?xml') or '<html' in low:
        return 'unsupported', 'an HTML or XML page, not a machine-readable file'
    if '\x00' in s[:1000]:
        return 'unsupported', 'binary data'
    first = s.split('\n', 1)[0]
    return 'csv', ('\t' if first.count('\t') > first.count(',') else ',')


def parse(path, member, file_id, meta_path, out):
    meta = new_meta('')
    holder = {}

    def w_factory(m):
        st = m['license_state'][:2]
        state = st if re.match(r'^[A-Z]{2}$', st) else ''
        d = date.fromisoformat(m['last_updated_on']) if m['last_updated_on'] else None
        holder['w'] = Writer(out, file_id, m['hospital_name'], state, d)
        return holder['w']

    kind, detail = detect(path, member)
    if kind == 'json':
        parse_json(path, member, w_factory, meta)
    elif kind == 'csv':
        with open_text(open_binary(path, member)) as t:
            parse_rows(csv_rows(t, detail), w_factory, meta)
    elif kind == 'xlsx':
        with zipfile.ZipFile(path) as z:
            parse_rows(xlsx_rows(z, member, xlsx_shared_strings(z)), w_factory, meta, 'xlsx')
    else:
        meta['format'] = 'unsupported'
        meta['error'] = detail
    w = holder.get('w')
    if w:
        w.flush()
        meta['rows'] = w.rows
        meta['payer_plans'] = len(w.payers)
    out.flush()
    with open(meta_path, 'w') as f:
        json.dump(meta, f, ensure_ascii=False)


def file_id_of(sha256_hex, member):
    h = hashlib.sha256((sha256_hex + '\0' + member).encode()).digest()
    return int.from_bytes(h[:8], 'big')


def main():
    cmd = sys.argv[1]
    if cmd == 'members':
        for m in members(sys.argv[2]):
            print(m)
    elif cmd == 'file-id':
        print(file_id_of(sys.argv[2], sys.argv[3] if len(sys.argv) > 3 else ''))
    elif cmd == 'parse':
        path, member, file_id, meta_path = sys.argv[2:6]
        out = io.TextIOWrapper(sys.stdout.buffer, encoding='utf-8', errors='surrogateescape',
                               newline='\n', write_through=False)
        try:
            parse(path, member, int(file_id), meta_path, out)
        except (ValueError, EOFError, zipfile.BadZipFile, zlib.error, gzip.BadGzipFile,
                UnicodeError, csv.Error, OSError) as e:
            # The file, not the parser: a JSON document cut off half way, a zip that will not
            # open, a CSV with a quote that never closes. Exit 3 tells the loader to drop what
            # was streamed and record the file as an error with this message. Anything else -
            # a KeyError, a TypeError - is a bug, and is left to fail the load.
            if isinstance(e, BrokenPipeError):
                raise
            meta = new_meta('error')
            meta['error'] = f'{type(e).__name__}: {e}'[:1000]
            with open(meta_path, 'w') as f:
                json.dump(meta, f, ensure_ascii=False)
            print(f'mrf.py: {meta["error"]}', file=sys.stderr)
            sys.exit(3)
    else:
        sys.exit(f'unknown command {cmd}')


if __name__ == '__main__':
    main()
