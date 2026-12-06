# prepass.py <all.tsv> <outdir> <jobs>
# Reads the Parquet footer of every DR4 file (range requests only) and records, per file, its row
# count, and per product and leaf path, how many nulls occur and the definition levels.
import os, subprocess, sys
from concurrent.futures import ThreadPoolExecutor
allf, out, jobs = sys.argv[1], sys.argv[2], int(sys.argv[3])
C = 'https://cdn.gea.esac.esa.int/'
os.makedirs(out, exist_ok=True)
prods = {}
for line in open(allf):
    k = line.split('\t')[0]
    if not k.endswith('.parquet') or '/data/' not in k:
        continue
    p, t = k[len('Gaia/gdr4/'):].split('/data/', 1)
    prods.setdefault(p, []).append(t)
tasks = []
for p, ts in prods.items():
    ts.sort()
    for i in range(0, len(ts), 300):
        tasks.append((p, i // 300, ts[i:i + 300]))


def run(task):
    p, n, ts = task
    base = f"{out}/{p.replace('/', '__')}__{n:04d}"
    if os.path.exists(base + '.done'):
        return 0
    url = C + 'Gaia/gdr4/' + p + '/data/' + ('{' + ','.join(ts) + '}' if len(ts) > 1 else ts[0])
    q = f"""
    CREATE TABLE m ENGINE = Memory AS SELECT _path AS path, num_rows, columns, row_groups
        FROM url('{url}', ParquetMetadata);
    SELECT path, num_rows FROM m INTO OUTFILE '{base}.files.tsv' TRUNCATE FORMAT TSV;
    SELECT c.2 AS leaf, sum(ifNull(c.6.2, 0)), sum(ifNull(c.6.1, 0)), countIf(NOT c.5 OR c.6.2 IS NULL)
        FROM m ARRAY JOIN row_groups AS rg ARRAY JOIN rg.6 AS c GROUP BY leaf
        INTO OUTFILE '{base}.nulls.tsv' TRUNCATE FORMAT TSV;
    SELECT DISTINCT c.2, c.3, c.4, c.5, c.6 FROM m ARRAY JOIN columns AS c
        INTO OUTFILE '{base}.levels.tsv' TRUNCATE FORMAT TSV;
    """
    for attempt in range(5):
        r = subprocess.run(['clickhouse', 'local', '--tmp', '--use_hive_partitioning=0',
                            '--http_max_tries=10', '--multiquery', '-q', q],
                           capture_output=True, text=True)
        if r.returncode == 0:
            got = sum(1 for _ in open(base + '.files.tsv'))
            if got == len(ts):
                open(base + '.done', 'w').close()
                return 0
            print(p, n, f'only {got} of {len(ts)} files', flush=True)
        else:
            print(p, n, 'attempt', attempt, r.stderr[:300].replace('\n', ' '), flush=True)
    return 1


with ThreadPoolExecutor(jobs) as ex:
    fails = sum(ex.map(run, tasks))
print('tasks', len(tasks), 'failed', fails, flush=True)
