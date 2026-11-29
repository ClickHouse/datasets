"""Reads one OMat24 release tarball from stdin (already gunzipped) and turns its ASE LMDB files into
batches of TSV for omat24/insert-batch.sh.

    curl ... | pigz -dc | python3 -E -P stream.py --workdir DIR --done FILE --insert CMD...

An .aselmdb file is an LMDB database written by fairchem's AseLMDBDatabase: the keys are the ASE DB
row ids as ASCII digits, plus `nextid` (and `deleted_ids`, if rows were ever deleted), and each
value is a zlib-compressed JSON object - the ASE row: numbers, positions, cell, pbc, energy,
forces, stress, a `data` dict with the OMat24 metadata. No pickle and no numpy encoding in the
files we have read; a value that is not that shape stops the load rather than being guessed at.
LMDB needs random access, so each member is copied to a file in --workdir and opened from there;
they are about 30-120 MB each.

Each output line is `<member>\\t<row id>\\t<the row's JSON>` (TSVRaw: JSON never contains a raw tab
or newline, which is checked). A batch ends at a member boundary once it reaches --batch-bytes,
and is handed to the insert command in a background thread while the next one is read, so the
download never waits on ClickHouse for longer than one batch. --done lists members already in the
table; they are skipped without being read. A failed insert stops the run with a non-zero exit.
"""
import argparse, json, os, queue, shutil, subprocess, sys, tarfile, threading, zlib

import lmdb

p = argparse.ArgumentParser()
p.add_argument('--workdir', required=True)
p.add_argument('--done', required=True, help='file with one already-loaded member name per line')
p.add_argument('--batch-bytes', type=int, default=2 << 30)
p.add_argument('--max-files', type=int, default=0, help='stop after this many new files (smoke tests only)')
p.add_argument('--insert', nargs=argparse.REMAINDER, required=True,
               help='command, called as CMD <batch file> <rows> <files> <seq>')
a = p.parse_args()

done = set(l.strip() for l in open(a.done) if l.strip())
os.makedirs(a.workdir, exist_ok=True)

q = queue.Queue(maxsize=1)
failure = []

def inserter():
    while True:
        item = q.get()
        if item is None:
            return
        path, rows, files, seq = item
        if failure:
            continue
        r = subprocess.run(a.insert + [path, str(rows), str(files), str(seq)])
        if r.returncode != 0:
            failure.append('insert of batch %d (%s) exited with %d' % (seq, path, r.returncode))
        else:
            os.unlink(path)

t = threading.Thread(target=inserter, daemon=True)
t.start()

seq = 0
batch = None
batch_rows = batch_files = batch_bytes = 0
stats = {'files': 0, 'skipped': 0, 'rows': 0, 'other_members': []}

def flush():
    global batch, batch_rows, batch_files, batch_bytes, seq
    if batch is None:
        return
    batch.close()
    q.put((batch.name, batch_rows, batch_files, seq))
    seq += 1
    batch = None
    batch_rows = batch_files = batch_bytes = 0

def check_failure():
    if failure:
        sys.exit('stream.py: ' + failure[0])

def load_member(name, path):
    """Appends every row of one .aselmdb file to the current batch; returns the row count."""
    global batch, batch_rows, batch_files, batch_bytes
    if batch is None:
        batch = open(os.path.join(a.workdir, 'batch-%05d.tsv' % seq), 'wb')
    n = 0
    nextid = deleted = None
    env = lmdb.open(path, subdir=False, readonly=True, lock=False, readahead=True, meminit=False)
    try:
        with env.begin() as txn:
            for k, v in txn.cursor():
                if not k.isdigit():
                    if k == b'nextid':
                        nextid = int(zlib.decompress(v))
                    elif k == b'deleted_ids':
                        deleted = json.loads(zlib.decompress(v))
                    elif k != b'metadata':
                        raise SystemExit('stream.py: %s: unexpected key %r' % (name, k))
                    continue
                raw = zlib.decompress(v)
                if raw[:1] != b'{' or b'\n' in raw or b'\t' in raw:
                    raise SystemExit('stream.py: %s row %s is not one-line JSON' % (name, k.decode()))
                line = b'%s\t%s\t%s\n' % (name.encode(), k, raw)
                batch.write(line)
                batch_bytes += len(line)
                n += 1
    finally:
        env.close()
    # The row ids run 1..nextid-1 less any deleted ones: anything else means rows we did not see.
    expect = None if nextid is None else nextid - 1 - len(deleted or [])
    if expect is not None and expect != n:
        raise SystemExit('stream.py: %s has %d rows, nextid says %d' % (name, n, expect))
    batch_rows += n
    # Only files with rows: insert-batch.sh checks this against uniqExact(source_file) of what it
    # staged, and an empty LMDB (the train tarballs have some; the val ones the smoke test used do
    # not) leaves no source_file behind. Counting it failed every batch that held one.
    if n:
        batch_files += 1
    return n

tf = tarfile.open(fileobj=sys.stdin.buffer, mode='r|')
for m in tf:
    check_failure()
    if not m.isfile():
        continue
    if m.name.endswith('.aselmdb'):
        if m.name in done:
            stats['skipped'] += 1
            continue
        tmp = os.path.join(a.workdir, 'member.aselmdb')
        with tf.extractfile(m) as src, open(tmp, 'wb') as dst:
            shutil.copyfileobj(src, dst, 16 << 20)
        if os.path.getsize(tmp) != m.size:
            sys.exit('stream.py: %s: short read' % m.name)
        stats['rows'] += load_member(m.name, tmp)
        stats['files'] += 1
        os.unlink(tmp)
        if batch_bytes >= a.batch_bytes:
            flush()
        if a.max_files and stats['files'] >= a.max_files:
            break
    elif m.name.endswith('.aselmdb-lock') or os.path.basename(m.name).startswith('metadata') and m.name.endswith('.npz'):
        continue
    else:
        stats['other_members'].append(m.name)
flush()
q.put(None)
t.join()
check_failure()
print(json.dumps(stats))
