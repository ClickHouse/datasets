"""Reads one Open Catalyst release archive (a tar stream on stdin, already gunzipped where the
archive is gzip) and turns its trajectory files into batches of TSV for insert-batch.sh.

    curl ... [| pigz -dc] | python3 -E -P stream.py --kind KIND --workdir DIR --done FILE \\
        [--base-offset N] --insert CMD...

KIND says what the members are:

  s2ef   OC20 S2EF: <n>.extxyz.xz, up to 5,000 frames each from different systems, paired with
         <n>.txt.xz giving `system_id,frame<k>,reference_energy` for each frame in order
  traj   OC20 relaxation trajectories: <system_id>.extxyz.xz, every frame of one relaxation
  odac   ODAC23: <sid>.extxyz, one relaxation per file, sid/fid/raw_y and more in each comment line
  ulm    OC22: <n>_<traj_id>.traj, ASE's binary trajectory format (ULM), read here without ASE

extxyz is ASE's extended XYZ: an atom count, a comment line of key=value pairs (Lattice,
Properties, energy, ...), then one line per atom with the columns Properties declares. The per-atom
columns we know are species, pos, forces, move_mask and tags; any other stops the run rather than
being dropped. Numbers are copied as text into ClickHouse array literals, never through a float,
so what is stored is exactly what the file says.

Each output line is one frame, tab-separated, columns as in FIELDS below. Batches end at a member
boundary once they reach --batch-bytes and go to the insert command in a background thread. --done
lists members already loaded (the `member` column: the extxyz or traj path); they are skipped.
--base-offset is where in the archive the stream starts (an HTTP range resume), so that
`archive_offset` - the member's tar header position - stays absolute. Parsing runs in --procs
worker processes; a bounded number of members are in flight, so memory stays flat.

--resume-file names where, after each batch is in, the offset a broken stream may safely restart
from is written. It is not the last member's offset: the two halves of an S2EF member need not be
adjacent (s2ef_train_all has 1081.extxyz.xz, then all of 6466, then 1081.txt.xz), so a member can
start before one that a committed batch holds and still be unfinished; restarting past its first
half lost it for good - four members of s2ef_train_all on 2026-12-02. The safe offset is the first
half of the earliest member still waiting for its partner when the batch's last member was sent.

--meta-dir: small metadata files the archives carry besides their members (system.txt, OC22's
split lists) are written there for the loader to check, instead of being refused as unknown.
"""
import argparse, collections, json, lzma, multiprocessing as mp, os, queue, re, struct, subprocess, sys, tarfile, threading

FIELDS = ['member', 'member_index', 'archive_offset', 'system_id', 'frame', 'reference_energy',
          'energy', 'total_energy', 'free_energy', 'symbols', 'positions', 'forces', 'move_mask',
          'tags', 'cell', 'pbc', 'info']

KV = re.compile(r'(\w+)=("(?:[^"\\]|\\.)*"|\S+)')
KNOWN_PROPS = {'species', 'pos', 'forces', 'move_mask', 'tags'}
NUM = re.compile(r'^[-+]?(\d+\.?\d*|\.\d+)([eE][-+]?\d+)?$')


class Bad(Exception):
    pass


def is_meta(kind, name):
    """Metadata files that come with the members: every OC20 trajectory archive has a system.txt
    (system_id,reference_energy - the same numbers as oc20_ref.pkl), and OC22's has the split
    lists in trajectories/oc22/*.txt."""
    base = os.path.basename(name)
    return (kind == 'traj' and base == 'system.txt') or (kind == 'ulm' and base.endswith('.txt'))


def num(s, what):
    if not NUM.match(s):
        raise Bad('%s is not a number: %r' % (what, s[:40]))
    return s


def esc(s):
    """A string for a ClickHouse quoted literal inside a TSVRaw field."""
    if '\t' in s or '\n' in s:
        raise Bad('tab or newline in a value: %r' % s[:80])
    return s.replace('\\', '\\\\').replace("'", "\\'")


def raw(s):
    """A string for a plain String field of TSVRaw, which is read as is: it only must not
    contain the separators."""
    if '\t' in s or '\n' in s:
        raise Bad('tab or newline in a value: %r' % s[:80])
    return s


def parse_extxyz(text, name):
    """Yields (natoms, info dict, columns dict) for every frame of an extxyz text."""
    lines = text.split('\n')
    i, n_lines = 0, len(lines)
    while i < n_lines:
        if lines[i].strip() == '':
            if any(l.strip() for l in lines[i:]):
                raise Bad('%s: blank line inside the file at line %d' % (name, i + 1))
            break
        natoms = int(lines[i])
        info = {}
        for k, v in KV.findall(lines[i + 1]):
            if v.startswith('"'):
                v = v[1:-1].replace('\\"', '"')
            info[k] = v
        props = info.pop('Properties', None)
        if props is None:
            raise Bad('%s: frame at line %d has no Properties' % (name, i + 1))
        p = props.split(':')
        spec, col = [], 0
        for j in range(0, len(p), 3):
            pname, ptype, pn = p[j], p[j + 1], int(p[j + 2])
            if pname not in KNOWN_PROPS:
                raise Bad('%s: unknown per-atom property %s' % (name, pname))
            spec.append((pname, col, pn))
            col += pn
        rows = lines[i + 2:i + 2 + natoms]
        if len(rows) != natoms:
            raise Bad('%s: frame at line %d is truncated' % (name, i + 1))
        toks = [r.split() for r in rows]
        if any(len(t) != col for t in toks):
            raise Bad('%s: frame at line %d has rows of the wrong width' % (name, i + 1))
        cols = {}
        for pname, c, pn in spec:
            cols[pname] = [t[c:c + pn] for t in toks]
        yield natoms, info, cols
        i += 2 + natoms


def frame_line(member, idx, offset, system_id, frame, ref, natoms, info, cols, kind):
    lattice = info.pop('Lattice', None)
    if lattice is None:
        raise Bad('%s frame %d: no Lattice' % (member, idx))
    lv = [num(x, 'Lattice') for x in lattice.split()]
    if len(lv) != 9:
        raise Bad('%s frame %d: Lattice has %d numbers' % (member, idx, len(lv)))
    pbc = info.pop('pbc', 'T T T').split()
    energy = info.pop('energy', None)
    if energy is None:
        raise Bad('%s frame %d: no energy' % (member, idx))
    num(energy, 'energy')
    free = info.pop('free_energy', '')
    if free:
        num(free, 'free_energy')
    total = energy
    if kind == 'odac':
        total = info.pop('raw_y', '')
        if total:
            num(total, 'raw_y')
    if 'species' not in cols or 'pos' not in cols or 'forces' not in cols:
        raise Bad('%s frame %d: species, pos and forces are required' % (member, idx))
    sym = '[' + ','.join("'%s'" % esc(s[0]) for s in cols['species']) + ']'
    # Per-atom numbers are not checked here: ClickHouse parses them into Array(Array(Float64)) and
    # fails the batch on anything that is not a number, which costs nothing extra.
    pos = '[' + ','.join('[%s,%s,%s]' % tuple(r) for r in cols['pos']) + ']'
    frc = '[' + ','.join('[%s,%s,%s]' % tuple(r) for r in cols['forces']) + ']'
    mm = '[' + ','.join('1' if r[0] in ('T', 'True', '1') else '0' for r in cols['move_mask']) + ']' if 'move_mask' in cols else '[]'
    tags = '[' + ','.join(r[0] for r in cols['tags']) + ']' if 'tags' in cols else '[]'
    cell = '[[%s,%s,%s],[%s,%s,%s],[%s,%s,%s]]' % tuple(lv)
    pb = '[' + ','.join('1' if x in ('T', 'True', '1') else '0' for x in pbc) + ']'
    return '\t'.join([raw(member), str(idx), str(offset), raw(system_id), str(frame), ref, energy, total,
                      free, sym, pos, frc, mm, tags, cell, pb, raw(json.dumps(info, separators=(',', ':')))]) + '\n'


def do_s2ef(task):
    member, offset, xz, txt = task
    text = lzma.decompress(xz).decode()
    meta = lzma.decompress(txt).decode().split('\n')
    meta = [m for m in meta if m.strip()]
    out = []
    for idx, (natoms, info, cols) in enumerate(parse_extxyz(text, member)):
        if idx >= len(meta):
            raise Bad('%s: more frames than lines in its .txt' % member)
        sid, fr, ref = meta[idx].split(',')
        if not fr.startswith('frame'):
            raise Bad('%s: bad frame field %r' % (member, fr))
        out.append(frame_line(member, idx, offset, sid, int(fr[5:]), num(ref, 'reference energy'),
                              natoms, info, cols, 's2ef'))
    if len(out) != len(meta):
        raise Bad('%s: %d frames, %d lines in its .txt' % (member, len(out), len(meta)))
    return ''.join(out), len(out)


def do_traj(task):
    member, offset, data = task
    text = lzma.decompress(data).decode()
    sid = os.path.basename(member)[:-len('.extxyz.xz')]
    out = [frame_line(member, idx, offset, sid, idx, '', natoms, info, cols, 'traj')
           for idx, (natoms, info, cols) in enumerate(parse_extxyz(text, member))]
    return ''.join(out), len(out)


def do_odac(task):
    member, offset, data = task
    text = data.decode()
    out = []
    for idx, (natoms, info, cols) in enumerate(parse_extxyz(text, member)):
        sid = info.pop('sid', None) or os.path.basename(member)[:-len('.extxyz')]
        fid = info.pop('fid', None)
        frame = int(fid) if fid is not None else idx
        out.append(frame_line(member, idx, offset, sid, frame, '', natoms, info, cols, 'odac'))
    return ''.join(out), len(out)


SYMBOLS = ('X H He Li Be B C N O F Ne Na Mg Al Si P S Cl Ar K Ca Sc Ti V Cr Mn Fe Co Ni Cu Zn Ga Ge As Se Br Kr '
           'Rb Sr Y Zr Nb Mo Tc Ru Rh Pd Ag Cd In Sn Sb Te I Xe Cs Ba La Ce Pr Nd Pm Sm Eu Gd Tb Dy Ho Er Tm '
           'Yb Lu Hf Ta W Re Os Ir Pt Au Hg Tl Pb Bi Po At Rn Fr Ra Ac Th Pa U Np Pu Am Cm Bk Cf Es Fm Md No '
           'Lr Rf Db Sg Bh Hs Mt Ds Rg Cn Nh Fl Mc Lv Ts Og').split()


def do_ulm(task):
    """ASE's ULM trajectory: '- of Ulm', a 16-byte tag, then version, item count and the position
    of an array of item offsets (little-endian int64). Each item is an int64 length and a JSON
    object; arrays are {"ndarray": [shape, dtype, file offset]} under a key ending in '.'. Items
    after the first repeat only what changed, so numbers/pbc/tags come from the first."""
    import numpy as np
    member, offset, b = task
    if b[:8] != b'- of Ulm' or b[8:24].decode().strip() != 'ASE-Trajectory':
        raise Bad('%s: not an ASE ULM trajectory' % member)
    version, nitems, pos0 = struct.unpack_from('<3q', b, 24)
    offsets = struct.unpack_from('<%dq' % nitems, b, pos0)

    def arr(d):
        shape, dtype, off = d['ndarray']
        n = 1
        for s in shape:
            n *= s
        return np.frombuffer(b, dtype=np.dtype(dtype).newbyteorder('<'), count=n, offset=off).reshape(shape)

    def f(x):
        return repr(float(x))

    base = os.path.basename(member)[:-len('.traj')]
    sid = base.split('_', 1)[1] if '_' in base and base.split('_', 1)[0].isdigit() else base
    first = None
    last_params = None
    out = []
    for idx, o in enumerate(offsets):
        n, = struct.unpack_from('<q', b, o)
        d = json.loads(b[o + 8:o + 8 + n])
        if idx == 0:
            first = d
        known = {'version', 'ase_version', 'pbc', 'numbers.', 'positions.', 'cell', 'calculator.',
                 'tags.', 'constraints', 'momenta.', 'masses.', 'initial_magmoms.', 'info'}
        unknown = set(d) - known
        if unknown:
            raise Bad('%s item %d: unknown keys %s' % (member, idx, sorted(unknown)))
        numbers = arr(d.get('numbers.') or first['numbers.'])
        natoms = len(numbers)
        pos = arr(d['positions.'])
        calc = d.get('calculator.') or {}
        if 'forces.' not in calc or 'energy' not in calc:
            raise Bad('%s item %d: no energy or forces' % (member, idx))
        frc = arr(calc['forces.'])
        if pos.shape != (natoms, 3) or frc.shape != (natoms, 3):
            raise Bad('%s item %d: array shapes do not match %d atoms' % (member, idx, natoms))
        cell = d.get('cell', first.get('cell'))
        pbc = d.get('pbc', first.get('pbc', [True, True, True]))
        tags_d = d.get('tags.') or first.get('tags.')
        info = {}
        for k, v in calc.items():
            if k in ('energy', 'free_energy', 'forces.'):
                continue
            if k == 'parameters':
                if v != last_params:
                    info['calculator_parameters'] = json.dumps(v, separators=(',', ':'))
                    last_params = v
                continue
            if k.endswith('.'):
                info[k[:-1]] = json.dumps(arr(v).tolist())
            else:
                info['calculator_name' if k == 'name' else k] = v if isinstance(v, str) else json.dumps(v)
        if 'constraints' in d:
            info['constraints'] = d['constraints'] if isinstance(d['constraints'], str) else json.dumps(d['constraints'])
        free = calc.get('free_energy')
        e = f(calc['energy'])
        line = '\t'.join([
            raw(member), str(idx), str(offset), raw(sid), str(idx), '', e, e,
            '' if free is None else f(free),
            '[' + ','.join("'%s'" % SYMBOLS[int(z)] for z in numbers) + ']',
            '[' + ','.join('[%s,%s,%s]' % (f(r[0]), f(r[1]), f(r[2])) for r in pos) + ']',
            '[' + ','.join('[%s,%s,%s]' % (f(r[0]), f(r[1]), f(r[2])) for r in frc) + ']',
            '[]',
            '[]' if tags_d is None else '[' + ','.join(str(int(t)) for t in arr(tags_d)) + ']',
            '[' + ','.join('[%s,%s,%s]' % (f(r[0]), f(r[1]), f(r[2])) for r in cell) + ']',
            '[' + ','.join('1' if x else '0' for x in pbc) + ']',
            raw(json.dumps(info, separators=(',', ':')))]) + '\n'
        out.append(line)
    return ''.join(out), len(out)


WORKERS = {'s2ef': do_s2ef, 'traj': do_traj, 'odac': do_odac, 'ulm': do_ulm}


def work(item):
    kind, task = item
    try:
        return WORKERS[kind](task) + (None,)
    except Bad as e:
        return None, 0, str(e)
    except Exception as e:  # noqa: BLE001 - report which member, then stop
        return None, 0, '%s: %s: %s' % (task[0], type(e).__name__, e)


def main():
    p = argparse.ArgumentParser()
    p.add_argument('--kind', required=True, choices=sorted(WORKERS))
    p.add_argument('--workdir', required=True)
    p.add_argument('--done', required=True)
    p.add_argument('--base-offset', type=int, default=0)
    p.add_argument('--batch-bytes', type=int, default=2 << 30)
    p.add_argument('--procs', type=int, default=4)
    p.add_argument('--max-members', type=int, default=0, help='stop after this many new members (smoke tests only)')
    p.add_argument('--resume-file', help='where the safe restart offset is written after each batch')
    p.add_argument('--meta-dir', help='where known metadata files are saved')
    p.add_argument('--insert', nargs=argparse.REMAINDER, required=True,
                   help='command, called as CMD <batch file> <frames> <members> <seq>')
    a = p.parse_args()

    done = set(l.rstrip('\n') for l in open(a.done) if l.strip())
    done_keys = {d[:-len('.extxyz.xz')] for d in done if d.endswith('.extxyz.xz')} if a.kind == 's2ef' else set()
    os.makedirs(a.workdir, exist_ok=True)
    stats = {'members': 0, 'skipped': 0, 'frames': 0, 'readme': {}, 'meta': [], 'other_members': [], 'unpaired': []}
    # The safe restart offset of each member sent to the pool, in the order imap returns them.
    lows = collections.deque()

    q = queue.Queue(maxsize=1)
    failure = []

    def inserter():
        while True:
            item = q.get()
            if item is None:
                return
            path, frames, members, seq, low = item
            if failure:
                continue
            r = subprocess.run(a.insert + [path, str(frames), str(members), str(seq)])
            if r.returncode != 0:
                failure.append('insert of batch %d exited with %d' % (seq, r.returncode))
            else:
                os.unlink(path)
                if a.resume_file and low is not None:
                    with open(a.resume_file + '.tmp', 'w') as f:
                        f.write('%d\n' % low)
                    os.replace(a.resume_file + '.tmp', a.resume_file)

    th = threading.Thread(target=inserter, daemon=True)
    th.start()

    inflight = threading.BoundedSemaphore(a.procs * 3)
    stop = threading.Event()

    def tasks():
        """Reads the tar and yields work in archive order. Runs in the pool's feeder thread."""
        tf = tarfile.open(fileobj=sys.stdin.buffer, mode='r|')
        pending = {}
        new = 0
        for m in tf:
            if stop.is_set() or failure:
                return
            if not m.isfile():
                continue
            name, off = m.name, a.base_offset + m.offset
            base = os.path.basename(name)
            if base.startswith('README') or base.endswith('.md'):
                stats['readme'][name] = tf.extractfile(m).read().decode(errors='replace')
                # Also on disk, at once: stats is printed only on a clean exit, and a stream that
                # breaks off later would otherwise lose the README and the frame count it states.
                with open(os.path.join(a.workdir, 'README.%d' % len(stats['readme'])), 'w') as f:
                    f.write(stats['readme'][name])
                continue
            if a.meta_dir and is_meta(a.kind, name):
                os.makedirs(a.meta_dir, exist_ok=True)
                with open(os.path.join(a.meta_dir, base), 'wb') as f:
                    f.write(tf.extractfile(m).read())
                stats['meta'].append(name)
                continue
            if a.kind == 's2ef' and (name.endswith('.extxyz.xz') or name.endswith('.txt.xz')):
                key = name.rsplit('.', 2)[0]
                if key in done_keys:
                    stats['skipped'] += 1
                    continue
                half = 'x' if name.endswith('.extxyz.xz') else 't'
                ent = pending.setdefault(key, {'off': off})
                ent[half] = tf.extractfile(m).read()
                if 'x' in ent and 't' in ent:
                    del pending[key]
                    inflight.acquire()
                    lows.append(min([ent['off']] + [e['off'] for e in pending.values()]))
                    yield ('s2ef', (key + '.extxyz.xz', ent['off'], ent['x'], ent['t']))
                    new += 1
            elif (a.kind == 'traj' and name.endswith('.extxyz.xz')) or (a.kind == 'odac' and name.endswith('.extxyz')) \
                    or (a.kind == 'ulm' and name.endswith('.traj')):
                if name in done:
                    stats['skipped'] += 1
                    continue
                inflight.acquire()
                lows.append(off)
                yield (a.kind, (name, off, tf.extractfile(m).read()))
                new += 1
            else:
                stats['other_members'].append(name)
            if a.max_members and new >= a.max_members:
                break
        stats['unpaired'] = sorted(pending)[:20]

    seq = 0
    batch = None
    bf = bm = bb = 0
    low = None
    ctx = mp.get_context('fork')
    with ctx.Pool(a.procs) as pool:
        for text, frames, err in pool.imap(work, tasks(), chunksize=1):
            inflight.release()
            low = lows.popleft()
            if err:
                stop.set()
                sys.exit('stream.py: ' + err)
            if failure:
                stop.set()
                sys.exit('stream.py: ' + failure[0])
            if batch is None:
                batch = open(os.path.join(a.workdir, 'batch-%05d.tsv' % seq), 'w')
            batch.write(text)
            bf += frames
            # Only members with frames: insert-batch checks this against uniqExact(member) of what
            # it staged, and an empty member leaves no row behind (the same trap omat24 hit).
            if frames:
                bm += 1
            bb += len(text)
            stats['members'] += 1
            stats['frames'] += frames
            if bb >= a.batch_bytes:
                batch.close()
                q.put((batch.name, bf, bm, seq, low))
                seq += 1
                batch, bf, bm, bb = None, 0, 0, 0
    if batch is not None:
        batch.close()
        q.put((batch.name, bf, bm, seq, low))
    q.put(None)
    th.join()
    if failure:
        sys.exit('stream.py: ' + failure[0])
    print(json.dumps(stats))


if __name__ == '__main__':
    main()
