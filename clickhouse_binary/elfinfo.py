#!/usr/bin/env python3
"""Everything clickhouse_binary needs from one ClickHouse binary, except the bytes themselves.

    elfinfo.py <binary> <out-dir>

writes three files into <out-dir>:

  ranges.tsv    start<TAB>symbol<TAB>section, sorted by start, the first at 0: a partition of the
                whole file into runs of bytes that share one symbol and one section. The byte table
                is the file joined to this (ASOF, offset >= start), so it must cover every offset.
  symbols.tsv   one row per symbol, as clickhouse_binary_symbols takes it.
  summary.json  the ELF metadata, the symbol counts and where the symbols came from.

ELF64 little-endian only - x86-64 and AArch64, which is everything ClickHouse has shipped as a
package. Anything else is refused rather than half-read.

WHERE THE SYMBOLS COME FROM, in order of preference, because the official binaries have carried
them four different ways:

  .symtab              23.x to 25.x: the full static symbol table, kept for stack traces.
  .gnu_debugdata       MiniDebugInfo, an xz-compressed ELF holding a .symtab - optional in 26.x.
  .clickhouse.symbols  26.x: ClickHouse's own compact table (src/Common/CompactSymbols.cpp),
                       address, size and name only, no type or binding.
  .dynsym              1.1 to 22.x: no .symtab, but the binary was linked with -rdynamic, so the
                       dynamic table exports most functions (127 thousand in 1.1.54318).

WHICH SYMBOL A BYTE BELONGS TO. Symbols overlap: aliases share a range (a C1 and C2 constructor,
`memcpy` and `__memcpy_avx_unaligned`), and in some tables a big symbol encloses small ones. A byte
gets the smallest symbol that covers it, and among equal ranges a function or object before an
untyped label, global before weak before local, then the lexicographically smallest name - so the
choice is deterministic. Every symbol is still in symbols.tsv.
"""
import hashlib
import json
import lzma
import os
import struct
import sys
import heapq
from compression import zstd

SHT = {0: 'NULL', 1: 'PROGBITS', 2: 'SYMTAB', 3: 'STRTAB', 4: 'RELA', 5: 'HASH', 6: 'DYNAMIC',
       7: 'NOTE', 8: 'NOBITS', 9: 'REL', 10: 'SHLIB', 11: 'DYNSYM', 14: 'INIT_ARRAY',
       15: 'FINI_ARRAY', 16: 'PREINIT_ARRAY', 17: 'GROUP', 18: 'SYMTAB_SHNDX', 19: 'RELR',
       0x6ffffff5: 'GNU_ATTRIBUTES', 0x6ffffff6: 'GNU_HASH', 0x6ffffff7: 'GNU_LIBLIST',
       0x6ffffffd: 'GNU_VERDEF', 0x6ffffffe: 'GNU_VERNEED', 0x6fffffff: 'GNU_VERSYM',
       0x6fff4c00: 'LLVM_ODRTAB', 0x6fff4c01: 'LLVM_LINKER_OPTIONS', 0x6fff4c03: 'LLVM_ADDRSIG',
       0x6fff4c04: 'LLVM_DEPENDENT_LIBRARIES', 0x6fff4c05: 'LLVM_SYMPART',
       0x6fff4c09: 'LLVM_BB_ADDR_MAP', 0x70000001: 'X86_64_UNWIND', 0x70000003: 'AARCH64_ATTRIBUTES'}
PT = {0: 'NULL', 1: 'LOAD', 2: 'DYNAMIC', 3: 'INTERP', 4: 'NOTE', 5: 'SHLIB', 6: 'PHDR', 7: 'TLS',
      0x6474e550: 'GNU_EH_FRAME', 0x6474e551: 'GNU_STACK', 0x6474e552: 'GNU_RELRO',
      0x6474e553: 'GNU_PROPERTY', 0x65041580: 'PAX_FLAGS', 0x6474e554: 'GNU_SFRAME',
      0x70000001: 'X86_64_UNWIND', 0x70000002: 'AARCH64_MEMTAG_MTE'}
ET = {0: 'NONE', 1: 'REL', 2: 'EXEC', 3: 'DYN', 4: 'CORE'}
EM = {62: 'x86_64', 183: 'aarch64', 3: 'i386', 40: 'arm', 21: 'ppc64', 22: 's390', 243: 'riscv'}
OSABI = {0: 'SYSV', 3: 'GNU', 9: 'FreeBSD'}
STT = {0: 'NOTYPE', 1: 'OBJECT', 2: 'FUNC', 3: 'SECTION', 4: 'FILE', 5: 'COMMON', 6: 'TLS',
       10: 'GNU_IFUNC'}
STB = {0: 'LOCAL', 1: 'GLOBAL', 2: 'WEAK', 10: 'GNU_UNIQUE'}
STV = {0: 'DEFAULT', 1: 'INTERNAL', 2: 'HIDDEN', 3: 'PROTECTED'}
SHN_UNDEF, SHN_LORESERVE, SHN_ABS, SHN_COMMON, SHN_XINDEX = 0, 0xff00, 0xfff1, 0xfff2, 0xffff
SHT_NOBITS = 8
STT_TLS = 6

# The byte table's `section` for the parts of the file that no section header describes.
ELF_HEADER, PROGRAM_HEADERS, SECTION_HEADERS = '[ELF header]', '[program headers]', '[section headers]'


def fail(msg):
    sys.exit('elfinfo: ' + msg)


def cstr(buf, off):
    end = buf.find(b'\0', off)
    return bytes(buf[off:end if end >= 0 else len(buf)])


class Elf:
    def __init__(self, data):
        self.data = data
        if data[:4] != b'\x7fELF':
            fail('not an ELF file')
        if data[4] != 2 or data[5] != 1:
            fail(f'unsupported ELF class {data[4]} / data encoding {data[5]}; only ELF64 LE is read')
        (self.type, self.machine, self.version, self.entry, self.phoff, self.shoff, self.flags,
         self.ehsize, self.phentsize, self.phnum, self.shentsize, self.shnum,
         self.shstrndx) = struct.unpack_from('<HHIQQQIHHHHHH', data, 16)
        self.osabi = data[7]
        self.sections = []
        if self.shoff and self.shnum:
            if self.shentsize != 64:
                fail('unexpected section header size')
            for i in range(self.shnum):
                (name, typ, flags, addr, off, size, link, info, align,
                 entsize) = struct.unpack_from('<IIQQQQIIQQ', data, self.shoff + 64 * i)
                self.sections.append(dict(index=i, name_off=name, type=typ, flags=flags, addr=addr,
                                          offset=off, size=size, link=link, info=info,
                                          align=align, entsize=entsize))
            strtab = self.sections[self.shstrndx]
            names = data[strtab['offset']:strtab['offset'] + strtab['size']]
            for s in self.sections:
                s['name'] = cstr(names, s['name_off']).decode('utf-8', 'replace')
        self.segments = []
        if self.phoff and self.phnum:
            for i in range(self.phnum):
                (typ, flags, off, vaddr, paddr, filesz, memsz,
                 align) = struct.unpack_from('<IIQQQQQQ', data, self.phoff + self.phentsize * i)
                self.segments.append(dict(type=typ, flags=flags, offset=off, vaddr=vaddr,
                                          paddr=paddr, filesz=filesz, memsz=memsz, align=align))

    def section(self, name):
        for s in self.sections:
            if s['name'] == name:
                return s
        return None

    def content(self, s):
        if s['type'] == SHT_NOBITS:
            return b''
        return self.data[s['offset']:s['offset'] + s['size']]

    def symtab(self, s):
        """(name, value, size, type, bind, visibility, shndx) for each entry of a SYMTAB/DYNSYM."""
        strs = self.content(self.sections[s['link']])
        out = []
        raw = self.content(s)
        for name, info, other, shndx, value, size in struct.iter_unpack('<IBBHQQ', raw[:len(raw) // 24 * 24]):
            out.append((cstr(strs, name) if name else b'', value, size, info & 0xf, info >> 4,
                        other & 3, shndx))
        return out

    def notes(self):
        """(name, type, desc) of every note, from the SHT_NOTE sections."""
        for s in self.sections:
            if s['type'] != 7:
                continue
            buf, pos = self.content(s), 0
            while pos + 12 <= len(buf):
                namesz, descsz, typ = struct.unpack_from('<III', buf, pos)
                pos += 12
                name = bytes(buf[pos:pos + namesz]).rstrip(b'\0')
                pos += (namesz + 3) & ~3
                desc = bytes(buf[pos:pos + descsz])
                pos += (descsz + 3) & ~3
                yield s['name'], name, typ, desc


def compact_symbols(blob):
    """Decodes a .clickhouse.symbols section: [(name, address, size)]. Format version 1."""
    if blob[:8] != b'CHSYMS\0\0':
        fail('.clickhouse.symbols: bad magic')
    version, header_size, name_count, address_count, per_granule, granules = struct.unpack_from('<IIQQII', blob, 8)
    if version != 1 or header_size != 88:
        fail(f'.clickhouse.symbols: unsupported format version {version}')
    (marks_off, marks_size, names_off, names_size, addr_off,
     addr_size) = struct.unpack_from('<QQQQQQ', blob, 40)

    def varuint(buf, pos):
        v = shift = 0
        while True:
            b = buf[pos]
            pos += 1
            v |= (b & 0x7f) << shift
            if not b & 0x80:
                return v, pos
            shift += 7

    names = []
    for g in range(granules):
        off, size = struct.unpack_from('<QQ', blob, marks_off + 16 * g)
        buf = zstd.decompress(bytes(blob[names_off + off:names_off + off + size]))
        pos, prev = 0, b''
        while pos < len(buf):
            shared, pos = varuint(buf, pos)
            n, pos = varuint(buf, pos)
            prev = prev[:shared] + buf[pos:pos + n]
            pos += n
            names.append(prev)
    if len(names) != name_count:
        fail(f'.clickhouse.symbols: {len(names)} names decoded, header says {name_count}')
    buf = zstd.decompress(bytes(blob[addr_off:addr_off + addr_size]))
    out, pos, addr = [], 0, 0
    while pos < len(buf):
        delta, pos = varuint(buf, pos)
        size, pos = varuint(buf, pos)
        idx, pos = varuint(buf, pos)
        addr += delta
        out.append((names[idx], addr, size))
    if len(out) != address_count:
        fail(f'.clickhouse.symbols: {len(out)} addresses decoded, header says {address_count}')
    return out


def tsv(b):
    """A bytes value escaped for TabSeparated."""
    return (b.replace(b'\\', b'\\\\').replace(b'\t', b'\\t').replace(b'\n', b'\\n')
             .replace(b'\r', b'\\r').replace(b'\0', b'\\0'))


def main():
    path, out_dir = sys.argv[1], sys.argv[2]
    with open(path, 'rb') as f:
        data = f.read()
    size = len(data)
    elf = Elf(data)

    # Sections that occupy bytes of the file, which is what the byte table can be labelled with.
    file_sections = sorted((s for s in elf.sections
                            if s['type'] not in (0, SHT_NOBITS) and s['size'] > 0),
                           key=lambda s: s['offset'])
    alloc_sections = sorted((s for s in elf.sections if s['flags'] & 2 and s['size'] > 0),
                            key=lambda s: s['addr'])

    def section_of_address(addr):
        # The last allocated section starting at or before addr that still contains it.
        lo, hi = 0, len(alloc_sections)
        while lo < hi:
            mid = (lo + hi) // 2
            if alloc_sections[mid]['addr'] <= addr:
                lo = mid + 1
            else:
                hi = mid
        for s in reversed(alloc_sections[max(0, lo - 3):lo]):
            if s['addr'] <= addr < s['addr'] + s['size'] and s['type'] != SHT_NOBITS:
                return s
        for s in reversed(alloc_sections[max(0, lo - 3):lo]):
            if s['addr'] <= addr < s['addr'] + s['size']:
                return s
        return None

    # ---- symbols -------------------------------------------------------------------------------
    source, raw = 'none', []   # raw: (name, value, size, type, bind, visibility, shndx or None)
    st = elf.section('.symtab')
    dd = elf.section('.gnu_debugdata')
    cs = elf.section('.clickhouse.symbols')
    ds = elf.section('.dynsym')
    if st is not None and st['size'] > 24:
        source, raw = 'symtab', elf.symtab(st)
    elif dd is not None:
        inner = Elf(lzma.decompress(elf.content(dd)))
        ist = inner.section('.symtab')
        if ist is None:
            fail('.gnu_debugdata holds no .symtab')
        source = 'gnu_debugdata'
        # The inner ELF has the same section headers as the outer one, so shndx carries over.
        raw = inner.symtab(ist)
    elif cs is not None:
        source = 'clickhouse.symbols'
        raw = [(n, a, sz, None, None, None, None) for n, a, sz in compact_symbols(elf.content(cs))]
    elif ds is not None and ds['size'] > 24:
        source, raw = 'dynsym', elf.symtab(ds)

    symbols = []  # (name, type, bind, visibility, section, address, size, offset or None)
    for name, value, sz, typ, bind, vis, shndx in raw:
        if not name or typ in (3, 4):     # unnamed, SECTION and FILE entries are not symbols
            continue
        # AArch64 mapping symbols - `$x` where code starts, `$d` where data does, 970 thousand of
        # them in an arm64 25.8 .symtab, more than the real symbols. They mark, they do not name,
        # and nm leaves them out unless asked (--special-syms); so does this.
        if elf.machine in (183, 40) and name[:1] == b'$' and name[1:2] in (b'x', b'd', b'a', b't') \
                and (len(name) == 2 or name[2:3] == b'.'):
            continue
        sec = None
        if typ == STT_TLS:
            # st_value of a TLS symbol is an offset into the TLS template, not an address.
            sec = elf.sections[shndx] if shndx and shndx < SHN_LORESERVE and shndx < len(elf.sections) else None
            off = None
            if sec is not None and sec['type'] != SHT_NOBITS:
                tls = [p for p in elf.segments if p['type'] == 7]
                if tls:
                    a = tls[0]['vaddr'] + value
                    if sec['addr'] <= a < sec['addr'] + sec['size']:
                        off = a - sec['addr'] + sec['offset']
        else:
            if shndx is not None and 0 < shndx < SHN_LORESERVE and shndx < len(elf.sections):
                sec = elf.sections[shndx]
            elif shndx is None or shndx == SHN_ABS:
                sec = section_of_address(value) if value else None
            off = None
            if sec is not None and sec['type'] != SHT_NOBITS and sec['flags'] & 2 \
                    and sec['addr'] <= value <= sec['addr'] + sec['size']:
                off = value - sec['addr'] + sec['offset']
        symbols.append((name, STT.get(typ, str(typ)) if typ is not None else '',
                        STB.get(bind, str(bind)) if bind is not None else '',
                        STV.get(vis, str(vis)) if vis is not None else '',
                        sec['name'] if sec is not None else
                        ('*UND*' if shndx == SHN_UNDEF else '*ABS*' if shndx == SHN_ABS else
                         '*COM*' if shndx == SHN_COMMON else ''),
                        value, sz, off))

    # ---- byte ranges -----------------------------------------------------------------------------
    type_rank = {'FUNC': 0, 'GNU_IFUNC': 0, 'OBJECT': 0, '': 1, 'NOTYPE': 2}
    bind_rank = {'GLOBAL': 0, 'GNU_UNIQUE': 0, '': 1, 'WEAK': 1, 'LOCAL': 2}
    paint = []
    for name, typ, bind, vis, sec, value, sz, off in symbols:
        if off is None or sz == 0 or off >= size:
            continue
        paint.append((off, min(off + sz, size), sz, type_rank.get(typ, 3), bind_rank.get(bind, 3), name))
    paint.sort()
    bounds = sorted({0, size} | {p[0] for p in paint} | {p[1] for p in paint})
    sym_runs = []   # (start, name)
    heap, i = [], 0
    for b in bounds[:-1]:
        while i < len(paint) and paint[i][0] == b:
            off, end, sz, tr, br, name = paint[i]
            heapq.heappush(heap, (sz, tr, br, name, end))
            i += 1
        while heap and heap[0][4] <= b:
            heapq.heappop(heap)
        sym_runs.append((b, heap[0][3] if heap else b''))

    # The parts of the file every ELF has outside any section.
    regions = [(0, elf.ehsize, ELF_HEADER)]
    if elf.phoff and elf.phnum:
        regions.append((elf.phoff, elf.phoff + elf.phentsize * elf.phnum, PROGRAM_HEADERS))
    if elf.shoff and elf.shnum:
        regions.append((elf.shoff, elf.shoff + elf.shentsize * elf.shnum, SECTION_HEADERS))
    regions += [(s['offset'], s['offset'] + s['size'], s['name']) for s in file_sections]
    regions.sort()
    sec_runs, pos = [], 0
    for start, end, name in regions:
        start, end = max(start, pos), min(end, size)
        if start >= end:
            continue
        if start > pos:
            sec_runs.append((pos, ''))
        sec_runs.append((start, name))
        pos = end
    if pos < size:
        sec_runs.append((pos, ''))
    if not sec_runs or sec_runs[0][0] != 0:
        sec_runs.insert(0, (0, ''))

    # Merge the two partitions of [0, size) into one, and drop runs that repeat the previous one.
    runs, a, b = [], 0, 0
    cur_sym, cur_sec = b'', ''
    starts = sorted({r[0] for r in sym_runs} | {r[0] for r in sec_runs})
    sym_at = dict(sym_runs)
    sec_at = dict(sec_runs)
    covered = 0
    for s in starts:
        if s in sym_at:
            cur_sym = sym_at[s]
        if s in sec_at:
            cur_sec = sec_at[s]
        if runs and runs[-1][1] == cur_sym and runs[-1][2] == cur_sec:
            continue
        runs.append((s, cur_sym, cur_sec))
    for k, (s, name, _) in enumerate(runs):
        if name:
            covered += (runs[k + 1][0] if k + 1 < len(runs) else size) - s

    os.makedirs(out_dir, exist_ok=True)
    with open(os.path.join(out_dir, 'ranges.tsv'), 'wb') as f:
        for s, name, sec in runs:
            f.write(b'%d\t%s\t%s\n' % (s, tsv(name), tsv(sec.encode())))
    with open(os.path.join(out_dir, 'symbols.tsv'), 'wb') as f:
        for name, typ, bind, vis, sec, value, sz, off in symbols:
            f.write(b'\t'.join((tsv(name), typ.encode(), bind.encode(), vis.encode(),
                                tsv(sec.encode()), b'%d' % value, b'%d' % sz,
                                b'\\N' if off is None else b'%d' % off)) + b'\n')

    # ---- metadata ------------------------------------------------------------------------------
    build_id, ch_hash, gold, abi = '', '', '', ''
    for sec, name, typ, desc in elf.notes():
        if name == b'GNU' and typ == 3:
            build_id = desc.hex()
        elif name == b'GNU' and typ == 4:
            gold = desc.rstrip(b'\0').decode('utf-8', 'replace')
        elif name == b'GNU' and typ == 1 and len(desc) >= 16:
            os_, a1, a2, a3 = struct.unpack_from('<IIII', desc)
            abi = f'{ {0: "Linux", 1: "Hurd", 2: "Solaris", 3: "FreeBSD"}.get(os_, os_)} {a1}.{a2}.{a3}'
        elif sec == '.note.ClickHouse.hash':
            ch_hash = desc.rstrip(b'\0').decode('ascii', 'replace')
    h = elf.section('.clickhouse.hash')
    if h is not None:
        ch_hash = bytes(elf.content(h)).rstrip(b'\0').decode('ascii', 'replace')
    comment = []
    c = elf.section('.comment')
    if c is not None:
        comment = [x.decode('utf-8', 'replace') for x in bytes(elf.content(c)).split(b'\0') if x]
    interp = ''
    for p in elf.segments:
        if p['type'] == 3:
            interp = bytes(elf.data[p['offset']:p['offset'] + p['filesz']]).rstrip(b'\0').decode('utf-8', 'replace')
    needed = []
    dyn = elf.section('.dynamic')
    if dyn is not None and dyn['link'] < len(elf.sections):
        strs = elf.content(elf.sections[dyn['link']])
        raw_dyn = elf.content(dyn)
        for tag, val in struct.iter_unpack('<qQ', raw_dyn[:len(raw_dyn) // 16 * 16]):
            if tag == 0:
                break
            if tag == 1:
                needed.append(cstr(strs, val).decode('utf-8', 'replace'))

    sized = [s for s in symbols if s[6] > 0]
    summary = dict(
        file_size=size,
        sha256=hashlib.sha256(data).hexdigest(),
        elf_type=ET.get(elf.type, str(elf.type)),
        machine=EM.get(elf.machine, str(elf.machine)),
        osabi=OSABI.get(elf.osabi, str(elf.osabi)),
        abi_tag=abi,
        entry=elf.entry,
        flags=elf.flags,
        build_id=build_id,
        clickhouse_hash=ch_hash,
        interpreter=interp,
        needed=needed,
        comment=comment,
        gold_version=gold,
        symbol_source=source,
        symbols=len(symbols),
        sized_symbols=len(sized),
        functions=sum(1 for s in symbols if s[1] in ('FUNC', 'GNU_IFUNC')),
        symbols_bytes=sum(s[6] for s in sized),
        bytes_with_symbol=covered,
        ranges=len(runs),
        **{'sections.name': [s['name'] for s in elf.sections],
           'sections.type': [SHT.get(s['type'], hex(s['type'])) for s in elf.sections],
           'sections.flags': [s['flags'] for s in elf.sections],
           'sections.address': [s['addr'] for s in elf.sections],
           'sections.offset': [s['offset'] for s in elf.sections],
           'sections.size': [s['size'] for s in elf.sections],
           'segments.type': [PT.get(p['type'], hex(p['type'])) for p in elf.segments],
           'segments.flags': [p['flags'] for p in elf.segments],
           'segments.offset': [p['offset'] for p in elf.segments],
           'segments.vaddr': [p['vaddr'] for p in elf.segments],
           'segments.filesz': [p['filesz'] for p in elf.segments],
           'segments.memsz': [p['memsz'] for p in elf.segments],
           'segments.align': [p['align'] for p in elf.segments]},
    )
    with open(os.path.join(out_dir, 'summary.json'), 'w') as f:
        json.dump(summary, f)


if __name__ == '__main__':
    main()
