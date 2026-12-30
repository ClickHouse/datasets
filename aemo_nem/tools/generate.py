#!/usr/bin/env python3
"""Writes aemo_nem/aemo_*.sql and aemo_nem/tables.tsv from AEMO's own data model.

    generate.py <datamodel.json> <files.tsv> <headers.tsv> <aemo_nem directory>

datamodel.json  tools/datamodel.py: tables, primary keys, types, comments
files.tsv       tools/inventory.py: every file of the archive
headers.tsv     tools/peek.py: header lines of old and new files, for columns AEMO has since dropped

tables.tsv maps what a file is called to the table it belongs to; load.sh reads nothing else.
"""
import collections, json, os, re, sys, uuid

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mapping import table_of, model_of  # noqa: E402

TZ = "'Australia/Brisbane'"

# The tables of the first pass: what was generated, consumed, traded and at what price, and who is who.
CORE = '''DISPATCHLOAD DISPATCH_UNIT_SCADA DISPATCHPRICE DISPATCHREGIONSUM DISPATCHINTERCONNECTORRES
DISPATCHCONSTRAINT DISPATCHCASESOLUTION DISPATCH_LOCAL_PRICE TRADINGPRICE TRADINGREGIONSUM TRADINGLOAD
TRADINGINTERCONNECT ROOFTOP_PV_ACTUAL DEMANDOPERATIONALACTUAL METERDATA_INTERCONNECTOR
METERDATA_AGGREGATE_READS METERDATA_INDIVIDUAL_READS INTERMITTENT_GEN_SCADA DUDETAIL DUDETAILSUMMARY
DISPATCHABLEUNIT GENUNITS GENUNITS_UNIT GENMETER STATION STATIONOWNER STATIONOWNERTRK
STATIONOPERATINGSTATUS STADUALLOC DUALLOC PARTICIPANT PARTICIPANTCLASS PARTICIPANTCATEGORY
PARTICIPANTCATEGORYALLOC REGION REGIONSTANDINGDATA INTERCONNECTOR INTERCONNECTORCONSTRAINT
LOSSMODEL LOSSFACTORMODEL TRANSMISSIONLOSSFACTOR MARKETNOTICETYPE'''.split()

# Dates that reach beyond 2105 or before 1971 somewhere ("2999/12/31" means for ever).
FAR = re.compile(r'(END|EXPIR|EFFECTIVE|START|AUTHORISED|COMMENC|CLOSE|DEREG|REGISTERED|FROM|TO$)')


# NUMBER(6,0) does not mean a whole number: DUDETAIL.REGISTEREDCAPACITY is one, and 13.55 in 2009. So only
# what is a number of something, a flag or a period is an integer, and every quantity is Float64.
WHOLE = re.compile(r'(NO|ID|FLAG|PERIOD|INTERVAL|VERSION|INTERVENTION|STATUS|COUNT|WEEK|YEAR|DAY|RUN|SEQ|NUMBER|TYPE|MODE|IND)$')


def sql_type(c, key, far=False, ms=False):
    """(ClickHouse type, codec) of one column of the model."""
    t, name = c['type'].replace(' ', ''), c['name']
    m = re.match(r'NUMBER(?:\((\d+)(?:,(\d+))?\))?', t)
    if t.startswith('DATE'):
        base = f'DateTime64(3, {TZ})' if ms else f'DateTime64(0, {TZ})' if far or FAR.search(name) else f'DateTime({TZ})'
        codec = 'Delta, ZSTD(3)'
    elif t.startswith('TIMESTAMP'):
        base, codec = f'DateTime64(3, {TZ})', 'Delta, ZSTD(3)'
    elif m or t.startswith(('INTEGER', 'FLOAT')):
        p, s = (int(m.group(1) or 38), int(m.group(2) or 0)) if m else (38, 0)
        if t.startswith('FLOAT') or s > 0 or not (m and m.group(1)) or not (key or WHOLE.search(name)):
            base, codec = 'Float64', 'ZSTD(3)'
        else:
            base = 'Int16' if p <= 4 else 'Int32' if p <= 9 else 'Int64' if p <= 18 else 'Float64'
            codec = 'ZSTD(3)' if base == 'Float64' else 'T64, ZSTD(3)'
    else:
        n = int((re.search(r'\((\d+)', t) or [0, '4000'])[1])
        return ('LowCardinality(String)' if n <= 100 else 'String'), 'ZSTD(3)'
    return (base if key else f'Nullable({base})'), codec


# (table, column) of dates that hold "for ever" although their name does not suggest it.
FAR_COLUMNS = {('NETWORK_RATING', 'LASTCHANGED')}

# Tables whose dates have milliseconds.
MILLISECONDS = {'NETWORK_EQUIPMENTDETAIL'}
# Tables in which AEMO's key is not unique: these columns are added to it, as a hash because they are Nullable.
# In March 2021 an interconnector has two sets of megawatts for the same offer time and period.
MORE_KEY = {'MNSP_BIDOFFERPERIOD': ['MAXAVAIL', 'FIXEDLOAD', 'PASAAVAILABILITY'] + [f'BANDAVAIL{i}' for i in range(1, 11)]}
# The same, for columns that are always there. When AEMO intervenes in the market, a forecast is run twice, and
# the documented keys do not tell the two apart: up to 40% of a month was lost. Found by tools/key_check.py.
KEY_TOO = {t: ['INTERVENTION'] for t in '''PREDISPATCHCONSTRAINT PREDISPATCHLOAD PREDISPATCHPRICE PREDISPATCHREGIONSUM
PREDISPATCHINTERCONNECTORRES PREDISPATCH_FCAS_REQ P5MIN_CONSTRAINTSOLUTION P5MIN_UNITSOLUTION P5MIN_REGIONSOLUTION
P5MIN_INTERCONNECTORSOLN'''.split()} | {'BILLING_CO2E_PUBLICATION': ['BILLRUNNO']}
# A table whose key changed is another table, with another place on the disk.
SECOND = {*KEY_TOO, 'MNSP_BIDOFFERPERIOD', 'PREDISPATCH_FCAS_REQ_D'}


def quote(s): return "'" + s.replace('\\', '\\\\').replace("'", "\\'") + "'"


def wrap(s, w=100):
    out, line = [], '--'
    for word in s.split():
        if len(line) + 1 + len(word) > w: out.append(line); line = '--'
        line += ' ' + word
    return '\n'.join(out + [line])


def main():
    dm, files, headers, outdir = sys.argv[1:5]
    dm = json.load(open(dm))
    stat = collections.defaultdict(lambda: dict(files=0, bytes=0, months=set(), names=set()))
    for l in open(files):
        month, folder, name, _, _, _, _, _, csize = l.rstrip('\n').split('\t')
        t = table_of(folder, name, month)
        if t is None: continue
        s = stat[t]
        s['files'] += 1; s['bytes'] += int(csize); s['months'].add(month); s['names'].add((folder, name))
    extra = collections.defaultdict(list)
    for l in open(headers):
        month, folder, name, h = l.rstrip('\n').split('\t')
        t = table_of(folder, name, month)
        if t is None: continue
        have = {c['name'] for c in dm[model_of(t)]['columns']}
        for c in h.split(',')[4:]:
            c = c.strip().strip('"').upper()
            if c and c not in have and c not in extra[t]: extra[t].append(c)

    for f in os.listdir(outdir):
        if re.match(r'aemo_.*\.sql$', f) and f != 'aemo_files.sql': os.remove(os.path.join(outdir, f))
    with open(os.path.join(outdir, 'tables.tsv'), 'w') as tsv:
        for t in sorted(stat, key=lambda t: (t not in CORE, stat[t]['bytes'])):
            s, m = stat[t], dm[model_of(t)]
            name = 'aemo_' + t.lower()
            print(name, t, 'core' if t in CORE else 'full', s['files'], s['bytes'], min(s['months']), max(s['months']), sep='\t', file=tsv)
            pk = list(m['pk'])
            cols = {c['name']: c for c in m['columns']}
            # The model documents the pre-dispatch tables with one row per forecast interval, its newest
            # run. That is what the _D files are; the full ones have a row per run.
            if t.startswith('PREDISPATCH') and model_of(t) == t and not t.endswith('_D') and 'PREDISPATCHSEQNO' in cols \
                    and any(f == 'PREDISP_ALL_DATA' for f, _ in s['names']) and 'PREDISPATCHSEQNO' not in pk:
                pk.append('PREDISPATCHSEQNO')
            pk += [c for c in KEY_TOO.get(t, []) if c not in pk]
            is_time = lambda c: cols[c]['type'].startswith(('DATE', 'TIMESTAMP'))
            is_text = lambda c: 'CHAR' in cols[c]['type']
            order = [c['name'] for c in m['columns'] if c['name'] in pk]
            # The run comes last: "this interval, as every run saw it" is the question.
            order.sort(key=lambda c: c == 'PREDISPATCHSEQNO')
            is_text_ = is_text
            is_text = lambda c: is_text_(c) and c != 'PREDISPATCHSEQNO'
            order = [c for c in order if is_text(c)] + [c for c in order if is_time(c)] + \
                    [c for c in order if not is_text(c) and not is_time(c)]
            order_sql = [c.lower() for c in order]
            if t in MORE_KEY: order_sql.append('cityHash64(' + ', '.join(f'ifNull({c.lower()}, -1)' for c in MORE_KEY[t]) + ')')
            defs = []
            for c in m['columns']:
                ty, codec = sql_type(c, c['name'] in pk, (t, c['name']) in FAR_COLUMNS, t in MILLISECONDS)
                com = c['comment'].strip()
                defs.append((c['name'].lower(), ty, codec, com))
            for c in extra[t]:
                ty = 'Nullable(Float64)' if not re.search(r'(ID|DATE|TIME|FLAG|TYPE|BY|CHANGED|TO)$', c) else 'LowCardinality(String)'
                defs.append((c.lower(), ty, 'ZSTD(3)', 'Only in older files; not in the current data model'))
            defs.append(('archive_month', 'Date', 'ZSTD(3)', 'Month of the archive the row was read from; 1970-01-01 for the live files'))
            w1 = max(len(d[0]) for d in defs) + 2
            w2 = max(len(d[1]) for d in defs)
            body = ',\n'.join(f"    {'`' + n + '`':<{w1}} {ty:<{w2}} CODEC({cd})" + (f' COMMENT {quote(cm)}' if cm else '')
                              for n, ty, cd, cm in defs)
            u = uuid.uuid5(uuid.NAMESPACE_URL, f'https://github.com/ClickHouse/datasets/{name}' + ('/2' if t in SECOND else ''))
            head = (f"-- AEMO {t}: {s['files']} files, {min(s['months']).replace('_', '-')} to "
                    f"{max(s['months']).replace('_', '-')}, {s['bytes'] / 1e9:.2f} GB zipped.\n"
                    f"-- Source: https://nemweb.com.au/Data_Archive/Wholesale_Electricity/MMSDM/\n--\n"
                    f"{wrap(m['comment'] or 'No description in the data model.')}\n--\n"
                    f"-- Generated by aemo_nem/tools/generate.py from AEMO's MMS Data Model Report.\n")
            open(os.path.join(outdir, name + '.sql'), 'w').write(
                f"{head}ATTACH TABLE datasets.{name} UUID '{u}'\n(\n{body}\n)\n"
                f"ENGINE = ReplacingMergeTree(archive_month)\nORDER BY ({', '.join(order_sql)})\n"
                f"SETTINGS disk = 'datasets', refresh_parts_interval = 21600;\n")
    print(len(stat), 'tables;', sum(len(v) for v in extra.values()), 'columns outside the model:',
          {k: v for k, v in extra.items() if v}, file=sys.stderr)


main()
