#!/usr/bin/env python3
"""Writes gaia/dr4_<table>.sql for every Gaia DR4 product, and gaia/dr4/products.tsv.

    python3 -I gaia/dr4/tools/generate.py <survey dir> <prepass dir>

The inputs come from the two tools beside this one, both of which only read Parquet footers:

  survey.py   per product: DESCRIBE of its first file (the ClickHouse type of every column) and the
              VOTable ESA embeds in every footer (each column's description and unit)
  prepass.py  per file: its row count; per product and Parquet leaf: how many nulls actually occur,
              summed over EVERY file of the product - not a sample

A column is Nullable here if and only if a null occurs in it somewhere in the release. The loader
reads with input_format_null_as_default = 0, so if ESA ever ships a null this did not see, the load
fails on it instead of writing a zero - which for parallax would put the star at infinity.
"""
import json, os, re, sys, uuid

survey_dir, prepass_dir = sys.argv[1], sys.argv[2]
here = os.path.dirname(os.path.abspath(__file__))
gaia = os.path.normpath(os.path.join(here, '..', '..'))

esa_names = [l.strip() for l in open(os.path.join(here, 'esa_table_names.txt')) if l.strip()]
by_squash = {re.sub(r'[^a-z0-9]', '', n): n for n in esa_names}

# Sort keys for the products that have no source_id, chosen by what each one is about. Everything
# with a source_id is ordered by it, and source_id's top bits are the HEALPix level 12 pixel, so that
# ordering is ordering by position on the sky - the same reason DR3's gaia_source is keyed on it.
KEYS = {
    'crowded_field_source_environment_match': ['cf_source_id', 'sea_source_id'],
    'interstellar_medium_params': ['healpix'],
    'interstellar_medium_spectra': ['healpix', 'lambda'],
    'oa_neuron_information': ['som_id', 'neuron_id'],
    'oa_neuron_xp_spectra': ['som_id', 'neuron_id'],
    'uca_neuron_information': ['som_id', 'neuron_id'],
    'uca_neuron_xp_spectra': ['som_id', 'neuron_id'],
    'total_galactic_extinction_map': ['healpix_level', 'healpix_id'],
    'total_galactic_extinction_map_opt': ['healpix_id'],
    'bam_observation': ['acq_time'],
    'commanded_scan_law': ['obmt_time'],
    'gaia_gap': ['start_time'],
    'gbot_observation': ['obs_time_jd'],
    'onboard_detection_af_xp': ['transit_id'],
    'onboard_detection_rvs': ['transit_id'],
    'crowded_field_coverage_map': ['region_name', 'healpix_level', 'healpix_id'],
    'crowded_field_image': ['image_id'],
    'crowded_field_image_summary': ['image_id'],
    'grav_lens_combination': ['lens_source_id'],
    'grav_lens_outlier': ['lens_source_id', 'transit_id', 'outlier_id'],
    'gbms_multiples': ['group_id', 'source_id1'],
    'gbms_selection_function': ['healpix_level5', 'g_bin_centre'],
    'onboard_sso_af_detection': ['number_mp', 'transit_id'],
    'alerts_mixedin_sourceids': ['alert_source_id'],
    'sso_alerts': ['alert_id', 'transit_id'],
}


def sql_str(s):
    return "'" + s.replace('\\', '\\\\').replace("'", "\\'") + "'"


def strip_nullable(t):
    return t[len('Nullable('):-1] if t.startswith('Nullable(') else t


def load_prepass(prod):
    stem = prod.replace('/', '__') + '__'
    nulls, rows, files = {}, 0, 0
    for f in sorted(os.listdir(prepass_dir)):
        if not f.startswith(stem) or not re.fullmatch(re.escape(stem) + r'\d{4}\.done', f):
            continue
        base = os.path.join(prepass_dir, f[:-5])
        for line in open(base + '.nulls.tsv'):
            leaf, n, _, nostats = line.rstrip('\n').split('\t')
            if nostats != '0':
                raise SystemExit(f'{prod}: {leaf} has row groups without statistics')
            nulls[leaf] = nulls.get(leaf, 0) + int(n)
        for line in open(base + '.files.tsv'):
            rows += int(line.rstrip('\n').split('\t')[1])
            files += 1
    return nulls, rows, files


products = []
for f in sorted(os.listdir(survey_dir)):
    d = json.load(open(os.path.join(survey_dir, f)))
    prod = d['product']
    leafname = prod.rsplit('/', 1)[-1]
    name = by_squash.get(leafname.lower())
    if not name:
        raise SystemExit(f'{prod}: no ESA table name matches')
    table = 'dr4_' + name
    nulls, rows, files = load_prepass(prod)
    if files != d['files']:
        raise SystemExit(f'{prod}: prepass saw {files} files, the listing has {d["files"]}')

    cols = []
    for col, t in d['describe']:
        leaves = {k: v for k, v in nulls.items() if k == col or k.startswith(col + '.')}
        if not leaves:
            raise SystemExit(f'{prod}: no statistics for {col}')
        n = sum(leaves.values())
        if t.startswith('Nullable('):
            t = t if n > 0 else strip_nullable(t)
        elif t.startswith('Array(Nullable(') and n == 0:
            t = 'Array(' + t[len('Array(Nullable('):-2] + ')'
        # Arrays otherwise keep the type ClickHouse reads them as. A null list arrives as an empty
        # array: ClickHouse has no Nullable(Array), and Parquet's null_count does not distinguish a
        # null list from a null element, so `n` cannot be used to decide more than the above.
        fld = d['fields'].get(col, {})
        desc = fld.get('description', '')
        unit = fld.get('unit', '')
        comment = desc + (f' [{unit}]' if unit else '')
        cols.append((col, t, comment, n))

    names = [c[0] for c in cols]
    if name in KEYS:
        key = KEYS[name]
    elif 'source_id' in names:
        key = ['source_id'] + [k for k in ('transit_id',) if k in names]
    else:
        raise SystemExit(f'{prod}: no source_id and no sort key chosen')
    for k in key:
        c = next((c for c in cols if c[0] == k), None)
        if c is None:
            raise SystemExit(f'{prod}: sort key column {k} does not exist')
        if c[3] > 0:
            raise SystemExit(f'{prod}: sort key column {k} has {c[3]} nulls')
        if c[1].startswith('Array'):
            raise SystemExit(f'{prod}: sort key column {k} is an array')

    tdesc = ''
    m = re.search(r'<TABLE\b[^>]*>\s*<DESCRIPTION>(.*?)</DESCRIPTION>', d['votable'], re.S)
    if m:
        tdesc = re.sub(r'\s+', ' ', m.group(1)).strip()

    width = max(len(c[0]) for c in cols) + 2
    twidth = max(len(c[1]) for c in cols)
    lines = []
    for i, (col, t, comment, _) in enumerate(cols):
        sep = ',' if i < len(cols) - 1 else ''
        lines.append(f'    {("`" + col + "`").ljust(width)} {t.ljust(twidth)} CODEC(ZSTD(3)) COMMENT {sql_str(comment)}{sep}')

    def wrap(text, width=98):
        out, line = [], ''
        for w in text.split():
            if line and len(line) + 1 + len(w) > width:
                out.append(line)
                line = w
            else:
                line = (line + ' ' + w).strip()
        if line:
            out.append(line)
        return ['-- ' + l for l in out]

    head = [f'-- Gaia DR4 {name}: {rows:,} rows from {files:,} Parquet files, {d["bytes"] / 1e9:,.1f} GB as ESA ships it.',
            f'-- Source: https://cdn.gea.esac.esa.int/Gaia/gdr4/{prod}/',
            f'-- Data model: https://gea.esac.esa.int/archive/documentation/GDR4/Gaia_archive/chap_datamodel/',
            '--']
    head += wrap(tdesc or f'The {name} table of Gaia DR4.')
    head += ['--',
             '-- Generated by gaia/dr4/tools/generate.py: types from the Parquet files, comments from the VOTable',
             '-- ESA embeds in them, Nullable exactly where a null occurs somewhere in the release.']
    ddl = '\n'.join(head) + f"""
ATTACH TABLE datasets.{table} UUID '{uuid.uuid5(uuid.NAMESPACE_URL, 'https://github.com/ClickHouse/datasets/' + table)}'
(
""" + '\n'.join(lines) + f"""
)
ENGINE = MergeTree
ORDER BY ({', '.join(key)})
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
"""
    open(os.path.join(gaia, table + '.sql'), 'w').write(ddl)
    products.append((table, prod, files, d['bytes'], rows, ','.join(key)))

with open(os.path.join(gaia, 'dr4', 'products.tsv'), 'w') as f:
    f.write('# table\tproduct directory under Gaia/gdr4/\tfiles\tbytes\trows\tsort key\n')
    for p in sorted(products):
        f.write('\t'.join(map(str, p)) + '\n')
print(len(products), 'tables written')
