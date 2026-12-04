"""Converts the MNIST family's source files into RowBinaryWithNamesAndTypes on stdout.

    python3 -I convert.py <table> <download directory> [<directory Pillow is installed in>]

Run with -I and from outside the download directory: the files are untrusted input, and nothing
here imports from where they are. Only the standard library, except Pillow for the Kanji PNGs;
-I hides PYTHONPATH and the user site-packages, so its directory is passed as an argument and
appended to sys.path - after the standard library, never before it.

The output format carries the column names and types in its header, so the server checks both
against the table instead of trusting their order. Every row count is checked against the count
the file's own header states before a single row is written: a truncated download fails here,
not as a table that is quietly short.
"""
import csv
import gzip
import io
import lzma
import os
import struct
import sys
import tarfile
import zipfile


def leb128(n):
    out = bytearray()
    while True:
        b = n & 0x7F
        n >>= 7
        if n:
            out.append(b | 0x80)
        else:
            out.append(b)
            return bytes(out)


def s(v):
    b = v if isinstance(v, bytes) else v.encode()
    return leb128(len(b)) + b


class Writer:
    """RowBinaryWithNamesAndTypes: a column count, the names, the types, then the rows."""

    def __init__(self, columns):
        self.out = sys.stdout.buffer
        self.columns = columns
        self.out.write(leb128(len(columns)))
        for name, _ in columns:
            self.out.write(s(name))
        for _, typ in columns:
            self.out.write(s(typ))
        self.rows = 0

    def row(self, *values):
        assert len(values) == len(self.columns)
        buf = bytearray()
        for (name, typ), v in zip(self.columns, values):
            nullable = typ.startswith('Nullable(')
            if nullable:
                if v is None:
                    buf.append(1)
                    continue
                buf.append(0)
                typ = typ[len('Nullable('):-1]
            if typ.startswith('LowCardinality('):
                typ = typ[len('LowCardinality('):-1]
            if typ == 'String':
                buf += s(v)
            elif typ.startswith('FixedString('):
                n = int(typ[len('FixedString('):-1])
                assert len(v) == n, (name, len(v), n)
                buf += v
            elif typ == 'UInt8':
                buf += struct.pack('<B', v)
            elif typ == 'UInt16':
                buf += struct.pack('<H', v)
            elif typ == 'UInt32':
                buf += struct.pack('<I', v)
            else:
                raise ValueError(typ)
        self.out.write(buf)
        self.rows += 1


def opener(path):
    if path.endswith('.gz'):
        return gzip.open(path, 'rb')
    if path.endswith('.xz'):
        return lzma.open(path, 'rb')
    return open(path, 'rb')


def idx(path):
    """An IDX file: magic (two zero bytes, a type code, the number of dimensions), the dimensions as
    big-endian int32, then the data in row-major order. Returns (dims, type code, data). `path`
    may also be a (name, gzipped bytes) pair, for a member read out of a zip."""
    if isinstance(path, tuple):
        path, data = path[0], gzip.decompress(path[1])
    else:
        with opener(path) as f:
            data = f.read()
    zero, typ, ndim = struct.unpack('>HBB', data[:4])
    if zero != 0:
        raise SystemExit(f'{path}: not an IDX file')
    dims = struct.unpack('>' + 'I' * ndim, data[4:4 + 4 * ndim])
    body = data[4 + 4 * ndim:]
    width = {0x08: 1, 0x0C: 4}[typ]
    expected = width
    for d in dims:
        expected *= d
    if len(body) != expected:
        raise SystemExit(f'{path}: {len(body)} bytes of data, the header says {expected}')
    return dims, typ, body


def idx_images(path, side=28):
    dims, typ, body = idx(path)
    if typ != 0x08 or len(dims) != 3 or dims[1:] != (side, side):
        raise SystemExit(f'{path}: expected N x {side} x {side} bytes, found {dims}')
    n = side * side
    return [body[i * n:(i + 1) * n] for i in range(dims[0])]


def idx_labels(path):
    dims, typ, body = idx(path)
    if typ != 0x08 or len(dims) != 1:
        raise SystemExit(f'{path}: expected a vector of bytes, found {dims}')
    return list(body)


def idx_int_rows(path, cols=8):
    """QMNIST's extended labels: an N x 8 matrix of big-endian int32."""
    dims, typ, body = idx(path)
    if typ != 0x0C or len(dims) != 2 or dims[1] != cols:
        raise SystemExit(f'{path}: expected N x {cols} int32, found {dims}')
    flat = struct.unpack('>' + 'i' * (dims[0] * cols), body)
    return [flat[i * cols:(i + 1) * cols] for i in range(dims[0])]


def npy_in_npz(path):
    """The single arr_0.npy inside a NumPy .npz: magic, version, a header dict, then the array."""
    with zipfile.ZipFile(path) as z:
        names = z.namelist()
        if names != ['arr_0.npy']:
            raise SystemExit(f'{path}: expected one arr_0.npy, found {names}')
        data = z.read('arr_0.npy')
    if data[:6] != b'\x93NUMPY':
        raise SystemExit(f'{path}: not a .npy')
    major = data[6]
    if major == 1:
        hlen = struct.unpack('<H', data[8:10])[0]
        start = 10
    else:
        hlen = struct.unpack('<I', data[8:12])[0]
        start = 12
    header = data[start:start + hlen].decode('latin-1')
    body = data[start + hlen:]
    # The header is a Python dict literal; parse the three keys rather than eval it.
    if "'descr': '|u1'" not in header or "'fortran_order': False" not in header:
        raise SystemExit(f'{path}: unexpected array header {header!r}')
    shape_txt = header.split("'shape': (")[1].split(')')[0]
    shape = tuple(int(x) for x in shape_txt.split(',') if x.strip())
    expected = 1
    for d in shape:
        expected *= d
    if len(body) != expected:
        raise SystemExit(f'{path}: {len(body)} bytes of data, the header says {expected}')
    return shape, body


def classmap(path):
    """index,codepoint,char"""
    with open(path, encoding='utf-8') as f:
        return {int(r['index']): (r['codepoint'], r['char']) for r in csv.DictReader(f)}


D = sys.argv[2] if len(sys.argv) > 2 else '.'
P = lambda name: os.path.join(D, name)
SPLITS = [('train', 'train'), ('test', 't10k')]


def provenance(row):
    """The eight QMNIST label columns -> (label, hsf series, writer, digit of writer, NIST class
    code, NIST index, duplicate of). The duplicate column is 0 when the digit duplicates nothing,
    which is also a valid index, so it becomes NULL here."""
    label, hsf, writer, k, code, nist, dup, unused = row
    return label, hsf, writer, k, code, nist, (dup if dup else None)


def table_mnist():
    w = Writer([('split', 'LowCardinality(String)'), ('id', 'UInt32'), ('label', 'UInt8'),
                ('hsf_series', 'UInt8'), ('writer_id', 'UInt16'), ('writer_digit', 'UInt8'),
                ('nist_index', 'UInt32'), ('pixels', 'String')])
    for split, prefix in SPLITS:
        images = idx_images(P(f'mnist-{prefix}-images-idx3-ubyte.gz'))
        labels = idx_labels(P(f'mnist-{prefix}-labels-idx1-ubyte.gz'))
        extended = idx_int_rows(P(f'qmnist-{split}-labels-idx2-int.gz'))
        if len(images) != len(labels):
            raise SystemExit(f'{split}: {len(images)} images, {len(labels)} labels')
        # QMNIST's training set is MNIST's, one for one and in order; its test set begins with
        # MNIST's 10,000 and goes on to 50,000 more. That alignment is what lets every MNIST digit
        # carry its writer, and it is checked rather than assumed: the label must agree for each.
        for i, (img, lab) in enumerate(zip(images, labels)):
            q, hsf, writer, k, code, nist, dup = provenance(extended[i])
            if q != lab:
                raise SystemExit(f'{split} {i}: MNIST says {lab}, QMNIST says {q}')
            w.row(split, i, lab, hsf, writer, k, nist, img)
    return w


def table_qmnist():
    w = Writer([('split', 'LowCardinality(String)'), ('id', 'UInt32'), ('label', 'UInt8'),
                ('hsf_series', 'UInt8'), ('writer_id', 'UInt16'), ('writer_digit', 'UInt8'),
                ('nist_class', 'UInt8'), ('nist_index', 'UInt32'), ('pixels', 'String')])
    for split, _ in SPLITS:
        images = idx_images(P(f'qmnist-{split}-images-idx3-ubyte.gz'))
        extended = idx_int_rows(P(f'qmnist-{split}-labels-idx2-int.gz'))
        if len(images) != len(extended):
            raise SystemExit(f'{split}: {len(images)} images, {len(extended)} labels')
        for i, (img, row) in enumerate(zip(images, extended)):
            label, hsf, writer, k, code, nist, dup = provenance(row)
            if dup is not None:
                raise SystemExit(f'qmnist {split} {i}: a duplicate, which QMNIST says never happens')
            w.row(split, i, label, hsf, writer, k, code, nist, img)
    return w


def table_xnist():
    w = Writer([('id', 'UInt32'), ('label', 'UInt8'),
                ('hsf_series', 'UInt8'), ('writer_id', 'UInt16'), ('writer_digit', 'UInt8'),
                ('nist_class', 'UInt8'), ('duplicate_of', 'Nullable(UInt32)'),
                ('pixels', 'String')])
    images = idx_images(P('xnist-images-idx3-ubyte.xz'))
    extended = idx_int_rows(P('xnist-labels-idx2-int.xz'))
    if len(images) != len(extended):
        raise SystemExit(f'xnist: {len(images)} images, {len(extended)} labels')
    for i, (img, row) in enumerate(zip(images, extended)):
        label, hsf, writer, k, code, nist, dup = provenance(row)
        # Column 5 is the digit's index in this very file; the README says so, and the id is it.
        if nist != i:
            raise SystemExit(f'xnist {i}: the label row says it is digit {nist}')
        w.row(i, label, hsf, writer, k, code, dup, img)
    return w


FASHION = ['T-shirt/top', 'Trouser', 'Pullover', 'Dress', 'Coat',
           'Sandal', 'Shirt', 'Sneaker', 'Bag', 'Ankle boot']


def table_fashion_mnist():
    w = Writer([('split', 'LowCardinality(String)'), ('id', 'UInt32'), ('label', 'UInt8'),
                ('label_name', 'LowCardinality(String)'), ('pixels', 'String')])
    for split, prefix in SPLITS:
        images = idx_images(P(f'fashion-{prefix}-images-idx3-ubyte.gz'))
        labels = idx_labels(P(f'fashion-{prefix}-labels-idx1-ubyte.gz'))
        if len(images) != len(labels):
            raise SystemExit(f'{split}: {len(images)} images, {len(labels)} labels')
        for i, (img, lab) in enumerate(zip(images, labels)):
            w.row(split, i, lab, FASHION[lab], img)
    return w


KUZUSHIJI = [('split', 'LowCardinality(String)'), ('id', 'UInt32'), ('label', 'UInt8'),
             ('codepoint', 'LowCardinality(String)'), ('char', 'LowCardinality(String)'), ('pixels', 'String')]


def table_kmnist():
    w = Writer(KUZUSHIJI)
    cm = classmap(P('kmnist_classmap.csv'))
    for split, prefix in SPLITS:
        images = idx_images(P(f'kmnist-{prefix}-images-idx3-ubyte.gz'))
        labels = idx_labels(P(f'kmnist-{prefix}-labels-idx1-ubyte.gz'))
        if len(images) != len(labels):
            raise SystemExit(f'{split}: {len(images)} images, {len(labels)} labels')
        for i, (img, lab) in enumerate(zip(images, labels)):
            w.row(split, i, lab, *cm[lab], img)
    return w


def table_kuzushiji49():
    w = Writer(KUZUSHIJI)
    cm = classmap(P('k49_classmap.csv'))
    for split in ('train', 'test'):
        shape, body = npy_in_npz(P(f'k49-{split}-imgs.npz'))
        lshape, labels = npy_in_npz(P(f'k49-{split}-labels.npz'))
        if shape[1:] != (28, 28) or lshape != (shape[0],):
            raise SystemExit(f'k49 {split}: images {shape}, labels {lshape}')
        for i in range(shape[0]):
            lab = labels[i]
            w.row(split, i, lab, *cm[lab], body[i * 784:(i + 1) * 784])
    return w


def table_kuzushiji_kanji():
    """kkanji.tar: kkanji2/U+XXXX/<16 hex digits>.png, 64 x 64 greyscale. The directory is the
    label; the file name is the only identifier the source gives a character."""
    if len(sys.argv) > 3:
        sys.path.append(sys.argv[3])
    from PIL import Image
    w = Writer([('codepoint', 'LowCardinality(String)'), ('char', 'LowCardinality(String)'), ('file', 'String'),
                ('pixels', 'String')])
    rows = []
    with tarfile.open(P('kkanji.tar')) as t:
        for m in t:
            if not m.isfile():
                continue
            parts = m.name.split('/')
            if len(parts) != 3 or not parts[1].startswith('U+') or not parts[2].endswith('.png'):
                raise SystemExit(f'kkanji: unexpected member {m.name}')
            img = Image.open(io.BytesIO(t.extractfile(m).read()))
            img.load()
            if img.size != (64, 64):
                raise SystemExit(f'kkanji: {m.name} is {img.size}')
            if img.mode != 'L':
                raise SystemExit(f'kkanji: {m.name} is mode {img.mode}, not greyscale')
            cp = parts[1]
            rows.append((cp, chr(int(cp[2:], 16)), parts[2][:-4], img.tobytes()))
    rows.sort()
    for r in rows:
        w.row(*r)
    return w


EMNIST_SPLITS = ['byclass', 'bymerge', 'balanced', 'letters', 'digits', 'mnist']


def table_emnist():
    """All six EMNIST splits. The images are stored transposed in the source - column-major, so
    drawn as they are they come out mirrored and rotated - and are turned the right way here, so
    that every table of this dataset has the same row-major layout."""
    w = Writer([('split_name', 'LowCardinality(String)'), ('split', 'LowCardinality(String)'), ('id', 'UInt32'),
                ('label', 'UInt8'), ('chars', 'LowCardinality(String)'), ('pixels', 'String')])
    with zipfile.ZipFile(P('gzip.zip')) as z:
        for name in EMNIST_SPLITS:
            mapping = {}
            for line in z.read(f'gzip/emnist-{name}-mapping.txt').decode().split('\n'):
                if line.strip():
                    f = [int(x) for x in line.split()]
                    mapping[f[0]] = ''.join(chr(c) for c in f[1:])
            for split in ('train', 'test'):
                member = lambda kind: (f'emnist-{name}-{split}-{kind}',
                                       z.read(f'gzip/emnist-{name}-{split}-{kind}-ubyte.gz'))
                images = idx_images(member('images-idx3'))
                labels = idx_labels(member('labels-idx1'))
                if len(images) != len(labels):
                    raise SystemExit(f'{name} {split}: {len(images)} images, {len(labels)} labels')
                for i, (img, lab) in enumerate(zip(images, labels)):
                    # Row r of the upright image is column r of the stored one.
                    t = b''.join(img[r::28] for r in range(28))
                    w.row(name, split, i, lab, mapping[lab], t)
    return w


if __name__ == '__main__':
    w = globals()['table_' + sys.argv[1]]()
    sys.stdout.buffer.flush()
    print(f'{sys.argv[1]}: {w.rows} rows', file=sys.stderr)
