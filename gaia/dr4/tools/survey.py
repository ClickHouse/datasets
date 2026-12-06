# survey.py <all.tsv> <outdir> <product-path e.g. Variability/VariAgn>
import json, re, subprocess, sys, urllib.request
allf, out, prod = sys.argv[1:4]
C = 'https://cdn.gea.esac.esa.int/'
keys = []
for line in open(allf):
    k, size, _ = line.rstrip('\n').split('\t')
    if k.startswith('Gaia/gdr4/' + prod + '/data/') and k.endswith('.parquet'):
        keys.append((k, int(size)))
keys.sort()
n = len(keys)
idx = sorted(set([0, n - 1] + [i * (n - 1) // 63 for i in range(64)])) if n > 64 else range(n)
sample = [keys[i][0] for i in idx]


def chl(q):
    r = subprocess.run(['clickhouse', 'local', '--tmp', '--use_hive_partitioning=0', '-q', q],
                       capture_output=True, text=True)
    if r.returncode:
        raise SystemExit(prod + ': ' + r.stderr[:2000])
    return r.stdout


first = C + sample[0]
desc = [l.split('\t')[:2] for l in chl(f"DESCRIBE url('{first}', Parquet)").splitlines()]
pre = C + 'Gaia/gdr4/' + prod + '/data/'
tails = [s[len('Gaia/gdr4/' + prod + '/data/'):] for s in sample]
glob = pre + ('{' + ','.join(tails) + '}' if len(tails) > 1 else tails[0])
stats = chl(f"""
SELECT c.1 AS path, sum(ifNull(c.6.2, 0)) AS nulls, countIf(NOT c.5 OR c.6.2 IS NULL) AS nostats,
       sum(rg.3) AS rows_seen
FROM url('{glob}', ParquetMetadata) ARRAY JOIN row_groups AS rg ARRAY JOIN rg.6 AS c
GROUP BY path FORMAT TSV""")
rows = chl(f"SELECT sum(num_rows), count() FROM url('{glob}', ParquetMetadata) FORMAT TSV").split()

req = urllib.request.Request(first, headers={'Range': 'bytes=-8'})
tail = urllib.request.urlopen(req, timeout=120).read()
flen = int.from_bytes(tail[:4], 'little')
req = urllib.request.Request(first, headers={'Range': f'bytes=-{flen + 8}'})
footer = urllib.request.urlopen(req, timeout=300).read()
m = re.search(rb'<\?xml.*?</VOTABLE>', footer, re.S)
fields = {}
vot = ''
if m:
    vot = m.group(0).decode('utf-8', 'replace')
    for f in re.finditer(r'<FIELD\b(.*?)(/>|>(.*?)</FIELD>)', vot, re.S):
        attrs = dict(re.findall(r'(\w+)="([^"]*)"', f.group(1)))
        d = re.search(r'<DESCRIPTION>(.*?)</DESCRIPTION>', f.group(3) or '', re.S)
        attrs['description'] = re.sub(r'\s+', ' ', d.group(1)).strip() if d else ''
        fields[attrs.get('name')] = attrs
json.dump({'product': prod, 'files': n, 'bytes': sum(s for _, s in keys), 'sample': sample,
           'describe': desc, 'stats': [l.split('\t') for l in stats.splitlines()],
           'sample_rows': rows, 'fields': fields, 'votable': vot},
          open(f"{out}/{prod.replace('/', '__')}.json", 'w'), indent=1)
print(prod, n, 'ok', len(desc), 'cols', len(fields), 'fields')
