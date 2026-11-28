#!/usr/bin/env python3
"""Turn VNDB's nightly database export into one TSV per ClickHouse table.

    convert.py types <schema_plain.sql>             -> "<table>\t<column>\t<clickhouse type>" lines
    convert.py check <schema_plain.sql> <columns>   -> exit 1 if the dump and the tables disagree
    convert.py tsv   <schema_plain.sql> <db dir> <outdir>
                                                    -> "<table>\t<rows>\t<sha1>" per table

The export (https://vndb.org/d14) is a directory of files in PostgreSQL's COPY text format, one
per table, each with a `.header` file naming its columns, plus `schema_plain.sql` describing them.
COPY text and ClickHouse's TabSeparated agree on everything that matters - `\\t`, `\\n`, `\\\\`,
`\\N` for NULL, and ClickHouse reads PostgreSQL's `t`/`f` booleans as they are - so every field
passes through byte for byte except arrays: `{a,"b,c"}` is not `['a','b,c']`, and those are
parsed and rewritten. That is what makes the whole 1.2 GB export convert in about a minute.

The ClickHouse types are derived from the PostgreSQL ones (see TYPES below), and the committed
vndb_<table>.sql files were generated from this same mapping. `check` compares the two before
anything is loaded, so a column VNDB adds, drops or retypes stops the load instead of shifting
every later column one place to the left.
"""

import hashlib
import os
import re
import sys

# PostgreSQL scalar type -> ClickHouse type. Anything else in schema_plain.sql is one of VNDB's
# enums (language, platform, char_role, ...), which is a short string with few distinct values.
TYPES = {
    'text': 'String',
    'smallint': 'Int16',
    'integer': 'Int32',
    'bigint': 'Int64',
    'boolean': 'Bool',
    'date': 'Date32',
    'uuid': 'UUID',
}
ENUM = 'LowCardinality(String)'


def parse_schema(path):
    """-> {table: [(column, pg_type, nullable)]}, in file order."""
    text = open(path, encoding='utf-8').read()
    tables = {}
    for m in re.finditer(r'CREATE TABLE (\w+) \((.*?)\n\);', text, re.S):
        cols, pk = [], set()
        for line in m.group(2).split('\n'):
            line = line.strip().rstrip(',')
            if not line:
                continue
            if line.startswith('PRIMARY KEY'):
                pk = {c.strip() for c in line[line.index('(') + 1:line.rindex(')')].split(',')}
                continue
            name, pg = line.split()[:2]
            cols.append([name, pg, 'NOT NULL' not in line])
        for c in cols:
            if c[0] in pk:
                c[2] = False        # a primary key column is NOT NULL whether it says so or not
        tables[m.group(1)] = [tuple(c) for c in cols]
    if not tables:
        sys.exit('no CREATE TABLE statements in ' + path)
    return tables


def ch_type(pg, nullable):
    if pg.endswith('[]'):
        # ClickHouse arrays cannot be Nullable; a NULL array is written as the empty one.
        base = pg[:-2]
        return 'Array(%s)' % TYPES.get(base, ENUM)
    t = TYPES.get(pg, ENUM)
    if nullable:
        if t == ENUM:
            return 'LowCardinality(Nullable(String))'
        return 'Nullable(%s)' % t
    return t


# --------------------------------------------------------------------------------------------
# Arrays. The same parser repology/convert.py uses on the same format.
# --------------------------------------------------------------------------------------------

_UNESCAPE = {'b': '\b', 'f': '\f', 'n': '\n', 'r': '\r', 't': '\t', 'v': '\v'}


def pg_unescape(s):
    """COPY text escaping -> the actual string."""
    if '\\' not in s:
        return s
    out, i, n = [], 0, len(s)
    while i < n:
        c = s[i]
        if c == '\\' and i + 1 < n:
            out.append(_UNESCAPE.get(s[i + 1], s[i + 1]))
            i += 2
        else:
            out.append(c)
            i += 1
    return ''.join(out)


def pg_array(s):
    """'{a,b,"c,d"}' -> ['a', 'b', 'c,d'], given s already unescaped. NULL elements -> None."""
    if not s or s == '{}':
        return []
    out, cur = [], []
    quoted = was_quoted = False
    i, n = 1, len(s) - 1
    while i < n:
        c = s[i]
        if quoted:
            if c == '\\':
                cur.append(s[i + 1])
                i += 2
                continue
            if c == '"':
                quoted = False
            else:
                cur.append(c)
        elif c == '"':
            quoted = was_quoted = True
        elif c == ',':
            v = ''.join(cur)
            out.append(None if v == 'NULL' and not was_quoted else v)
            cur, was_quoted = [], False
        else:
            cur.append(c)
        i += 1
    v = ''.join(cur)
    out.append(None if v == 'NULL' and not was_quoted else v)
    return out


def ch_string(s):
    """A single-quoted ClickHouse literal for inside an array, escaped exactly once.

    TabSeparated hands an Array field to the array reader as it stands, so this escaping is the
    whole escaping and the field is not TSV-escaped again - see clickhouse-loader-traps.
    """
    return "'" + (s.replace('\\', '\\\\').replace("'", "\\'")
                   .replace('\t', '\\t').replace('\n', '\\n').replace('\r', '\\r')) + "'"


def array_writer(pg_base):
    numeric = pg_base in ('smallint', 'integer', 'bigint')

    def write(field):
        if field == '\\N':
            return '[]'
        items = pg_array(pg_unescape(field))
        if numeric:
            if any(v is None or not re.fullmatch(r'-?\d+', v) for v in items):
                raise ValueError('not an integer array: %r' % field)
            return '[' + ','.join(items) + ']'
        if any(v is None for v in items):
            raise ValueError('NULL inside a text array: %r' % field)
        return '[' + ','.join(ch_string(v) for v in items) + ']'
    return write


# --------------------------------------------------------------------------------------------

def cmd_types(schema):
    for table, cols in parse_schema(schema).items():
        for name, pg, nullable in cols:
            print('%s\t%s\t%s' % (table, name, ch_type(pg, nullable)))


def cmd_check(schema, columns_file):
    """columns_file: "<table>\t<column>\t<type>" from system.columns, ordered by position."""
    want = {}
    for line in open(columns_file, encoding='utf-8'):
        t, c, ty = line.rstrip('\n').split('\t')
        want.setdefault(t, []).append((c, ty))
    have = {t: [(c, ch_type(pg, nl)) for c, pg, nl in cols]
            for t, cols in parse_schema(schema).items()}
    bad = []
    for t in sorted(set(want) | set(have)):
        if t not in have:
            bad.append('%s: published here but no longer in the dump' % t)
        elif t not in want:
            bad.append('%s: new in the dump, no vndb_%s.sql for it' % (t, t))
        elif want[t] != have[t]:
            bad.append('%s: columns differ\n  dump:   %s\n  tables: %s' % (t, have[t], want[t]))
    if bad:
        sys.exit('the dump does not match the tables:\n' + '\n'.join(bad))


def cmd_tsv(schema, dbdir, outdir):
    tables = parse_schema(schema)
    os.makedirs(outdir, exist_ok=True)
    for table, cols in tables.items():
        header = open(os.path.join(dbdir, table + '.header'), encoding='utf-8').read().split()
        if header != [c[0] for c in cols]:
            sys.exit('%s: the .header %s is not the schema %s' % (table, header, [c[0] for c in cols]))
        writers = [(i, array_writer(pg[:-2])) for i, (_, pg, _) in enumerate(cols) if pg.endswith('[]')]
        ncols = len(cols)
        rows, h = 0, hashlib.sha1()
        with open(os.path.join(dbdir, table), encoding='utf-8', newline='\n') as src, \
             open(os.path.join(outdir, table + '.tsv'), 'w', encoding='utf-8', newline='\n') as dst:
            for line in src:
                if writers:
                    f = line.rstrip('\n').split('\t')
                    if len(f) != ncols:
                        sys.exit('%s line %d: %d fields, expected %d' % (table, rows + 1, len(f), ncols))
                    for i, w in writers:
                        try:
                            f[i] = w(f[i])
                        except ValueError as e:
                            sys.exit('%s line %d, %s: %s' % (table, rows + 1, cols[i][0], e))
                    line = '\t'.join(f) + '\n'
                elif line.count('\t') != ncols - 1:
                    sys.exit('%s line %d: %d fields, expected %d'
                             % (table, rows + 1, line.count('\t') + 1, ncols))
                dst.write(line)
                h.update(line.encode('utf-8'))
                rows += 1
        print('%s\t%d\t%s' % (table, rows, h.hexdigest()), flush=True)


if __name__ == '__main__':
    cmd, args = sys.argv[1], sys.argv[2:]
    {'types': cmd_types, 'check': cmd_check, 'tsv': cmd_tsv}[cmd](*args)
