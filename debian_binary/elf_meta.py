#!/usr/bin/env python3
"""Read ELF metadata out of the files of debian_binary_files, without running any of them.

Input, on stdin, is ClickHouse RowBinary of (sha256 FixedString(32), size UInt64,
kind String, content String), where kind is 'elf', 'ar' (a static library) or 'xz' (a
compressed kernel module). Output is one RowBinary file per table in --out, in the column order
of the matching .sql file, and summary.json with the row count of each.

THE INPUT IS HOSTILE BY ASSUMPTION. These are the bytes of 80,000 packages, and an ELF parser is a
classic attack surface - binutils' readelf and libbfd have had dozens of memory-safety CVEs from
crafted files. So:

- Nothing here is native code that parses the input: pyelftools is pure Python, and the ar, note,
  .comment, debug-link and Go build-info readers below are a few lines of bounds-checked slicing
  each. A malformed file can raise an exception or run out of time; it cannot corrupt memory.
  The one native decoder is liblzma (via `lzma`) for .ko.xz, bounded by memlimit and max_length.
- Nothing is executed: no ldd (which runs the program's interpreter), no readelf, no `file`.
- Every object gets a time budget (signal.setitimer), and an object that blows it, or raises,
  keeps whatever was read before the failure, with `error` saying what happened.
- The caller runs this inside bubblewrap with no network, a read-only /usr, no /home, and a
  memory rlimit (elf_sandbox in lib.sh); the only writable places are --out and --claims.

Objects are keyed by the SHA-256 of their bytes. A file and an archive member with the same bytes
are one object, read once: --claims is a directory shared by the parallel chunk workers, and an
object is emitted by the chunk that first creates claims/<hex> (O_EXCL), or by a re-run of that
same chunk. --known lists the objects an earlier run already wrote, so that an incremental run
does not write them again: a new static library is mostly members some other one already had.
"""
import argparse
import hashlib
import io
import json
import lzma
import mmap
import os
import re
import signal
import struct
import sys

# pyelftools comes from a directory of its own (--lib), pinned, installed by elf_sandbox; -I
# hides the user site and the sandbox has no /home, so it is never whatever happens to be around.
if "--lib" in sys.argv:
    sys.path.insert(0, sys.argv[sys.argv.index("--lib") + 1])

from elftools.elf.dynamic import DynamicSection
from elftools.elf.elffile import ELFFile
from elftools.elf.gnuversions import GNUVerDefSection, GNUVerNeedSection, GNUVerSymSection
from elftools.elf.sections import NoteSection, SymbolTableSection

MAX_OBJECT_BYTES = 1 << 30          # the same cut as the content column
OBJECT_SECONDS = float(os.environ.get("ELF_OBJECT_SECONDS", "300"))
MAX_DWARF_UNITS = int(os.environ.get("ELF_MAX_DWARF_UNITS", "200000"))
MAX_AR_MEMBERS = 1_000_000


class Timeout(BaseException):   # not Exception: the per-section handlers must not swallow it
    pass


def _alarm(signum, frame):
    raise Timeout(f"over the {OBJECT_SECONDS:g} s budget")


################################################################################
# RowBinary
################################################################################

def varint(n):
    out = bytearray()
    while True:
        b = n & 0x7F
        n >>= 7
        if n:
            out.append(b | 0x80)
        else:
            out.append(b)
            return bytes(out)


def enc_str(v):
    if isinstance(v, str):
        v = v.encode("utf-8", "surrogateescape")
    return varint(len(v)) + v


ENC = {
    "String": enc_str,
    "FixedString(32)": lambda v: v,
    "UInt8": lambda v: struct.pack("<B", v & 0xFF),
    "Bool": lambda v: b"\x01" if v else b"\x00",
    "UInt16": lambda v: struct.pack("<H", v & 0xFFFF),
    "UInt32": lambda v: struct.pack("<I", v & 0xFFFFFFFF),
    "Int32": lambda v: struct.pack("<i", v),
    "UInt64": lambda v: struct.pack("<Q", v & 0xFFFFFFFFFFFFFFFF),
    "Array(String)": lambda v: varint(len(v)) + b"".join(enc_str(x) for x in v),
    "Array(Tuple(String, String))":
        lambda v: varint(len(v)) + b"".join(enc_str(a) + enc_str(b) for a, b in v),
}

# Column order = the order in the .sql files. LowCardinality(String) is written as String.
SCHEMAS = {
    "elf": [
        ("sha256", "FixedString(32)"), ("size", "UInt64"), ("truncated", "Bool"),
        ("class", "UInt8"), ("byte_order", "String"), ("osabi", "String"),
        ("abi_version", "UInt8"), ("type", "String"), ("machine", "String"),
        ("machine_code", "UInt16"), ("flags", "UInt32"), ("entry", "UInt64"),
        ("segments", "UInt32"), ("sections", "UInt32"),
        ("interpreter", "String"), ("soname", "String"), ("needed", "Array(String)"),
        ("rpath", "String"), ("runpath", "String"),
        ("version_needs", "Array(Tuple(String, String))"), ("version_defs", "Array(String)"),
        ("build_id", "String"), ("debuglink", "String"), ("debugaltlink", "String"),
        ("abi_tag", "String"), ("properties", "Array(String)"), ("package_note", "String"),
        ("comment", "Array(String)"), ("go_version", "String"), ("go_modinfo", "String"),
        ("pie", "Bool"), ("relro", "String"), ("bind_now", "Bool"), ("stack", "String"),
        ("textrel", "Bool"), ("stack_protector", "Bool"), ("fortified", "Array(String)"),
        ("dynamic_symbols", "UInt32"), ("static_symbols", "UInt32"),
        ("imports", "UInt32"), ("exports", "UInt32"),
        ("stripped", "Bool"), ("debug_info", "Bool"), ("error", "String"),
    ],
    "sections": [
        ("sha256", "FixedString(32)"), ("number", "UInt32"), ("name", "String"),
        ("type", "String"), ("flags", "UInt64"), ("flag_letters", "String"),
        ("address", "UInt64"), ("offset", "UInt64"), ("size", "UInt64"),
        ("entry_size", "UInt64"), ("alignment", "UInt64"), ("link", "UInt32"), ("info", "UInt32"),
    ],
    "segments": [
        ("sha256", "FixedString(32)"), ("number", "UInt32"), ("type", "String"),
        ("flags", "String"), ("offset", "UInt64"), ("virtual_address", "UInt64"),
        ("physical_address", "UInt64"), ("file_size", "UInt64"), ("memory_size", "UInt64"),
        ("alignment", "UInt64"), ("section_names", "Array(String)"),
    ],
    "dynamic": [
        ("sha256", "FixedString(32)"), ("number", "UInt32"), ("tag", "String"),
        ("value", "UInt64"), ("string", "String"),
    ],
    "symbols": [
        ("sha256", "FixedString(32)"), ("table", "String"), ("number", "UInt32"),
        ("name", "String"), ("value", "UInt64"), ("size", "UInt64"), ("type", "String"),
        ("bind", "String"), ("visibility", "String"), ("section", "String"),
        ("version", "String"), ("version_hidden", "Bool"),
    ],
    "notes": [
        ("sha256", "FixedString(32)"), ("section", "String"), ("number", "UInt32"),
        ("owner", "String"), ("type", "UInt32"), ("description", "String"),
    ],
    "dwarf_units": [
        ("sha256", "FixedString(32)"), ("offset", "UInt64"), ("version", "UInt16"),
        ("tag", "String"), ("address_size", "UInt8"), ("name", "String"),
        ("directory", "String"), ("producer", "String"), ("language", "String"),
    ],
    "archive_members": [
        ("container_sha256", "FixedString(32)"), ("container", "String"), ("number", "UInt32"),
        ("name", "String"), ("offset", "UInt64"), ("size", "UInt64"), ("mtime", "UInt64"),
        ("uid", "UInt32"), ("gid", "UInt32"), ("mode", "UInt32"), ("kind", "String"),
        ("sha256", "FixedString(32)"), ("error", "String"),
    ],
}


class Out:
    def __init__(self, directory):
        self.files = {t: open(os.path.join(directory, t + ".rb"), "wb") for t in SCHEMAS}
        self.counts = {t: 0 for t in SCHEMAS}

    def write(self, table, rows):
        cols = SCHEMAS[table]
        f = self.files[table]
        for r in rows:
            f.write(b"".join(ENC[ty](r[name]) for name, ty in cols))
        self.counts[table] += len(rows)

    def close(self):
        for f in self.files.values():
            f.close()


################################################################################
# Small readers that do not need pyelftools
################################################################################

def cstr(b):
    i = b.find(b"\0")
    return b if i < 0 else b[:i]


def text(b):
    return b.decode("utf-8", "surrogateescape")


def parse_notes(data, little, align):
    """(owner, type, desc) per note. align is 4, or 8 for SHT_NOTE sections aligned to 8."""
    fmt = "<III" if little else ">III"
    align = 8 if align == 8 else 4
    pos, out = 0, []
    while pos + 12 <= len(data) and len(out) < 10000:
        namesz, descsz, ntype = struct.unpack_from(fmt, data, pos)
        pos += 12
        name_end = pos + namesz
        desc_start = (name_end + align - 1) & ~(align - 1)
        desc_end = desc_start + descsz
        if name_end > len(data) or desc_end > len(data):
            raise ValueError(f"note at {pos - 12} runs past its section")
        out.append((text(cstr(data[pos:name_end])), ntype, data[desc_start:desc_end]))
        pos = (desc_end + align - 1) & ~(align - 1)
    return out


GNU_PROPERTY_NAMES = {
    1: "stack_size", 2: "no_copy_on_protected",
    0xc0000002: "x86_feature_1_and", 0xc0008002: "x86_isa_1_needed",
    0xc0010002: "x86_isa_1_used", 0xc0010001: "x86_feature_2_used",
    0xc0008001: "x86_feature_2_needed", 0xc0000000: "aarch64_feature_1_and",
    0xb0000000: "1_needed",
}
X86_FEATURE_1 = {1: "IBT", 2: "SHSTK", 4: "LAM_U48", 8: "LAM_U57"}
X86_ISA_1 = {1: "x86-64-baseline", 2: "x86-64-v2", 4: "x86-64-v3", 8: "x86-64-v4"}
AARCH64_FEATURE_1 = {1: "BTI", 2: "PAC", 4: "GCS"}


def bits(v, names):
    out = [n for b, n in names.items() if v & b]
    rest = v & ~sum(names)
    if rest:
        out.append(hex(rest))
    return ",".join(out)


def gnu_properties(desc, little, elfclass):
    fmt = "<II" if little else ">II"
    align = 8 if elfclass == 64 else 4
    pos, out = 0, []
    while pos + 8 <= len(desc) and len(out) < 100:
        ptype, size = struct.unpack_from(fmt, desc, pos)
        pos += 8
        data = desc[pos:pos + size]
        pos = (pos + size + align - 1) & ~(align - 1)
        name = GNU_PROPERTY_NAMES.get(ptype, hex(ptype))
        if size == 4 and len(data) == 4:
            v = struct.unpack("<I" if little else ">I", data)[0]
            if ptype == 0xc0000002:
                out.append(f"{name}:{bits(v, X86_FEATURE_1)}")
            elif ptype in (0xc0008002, 0xc0010002):
                out.append(f"{name}:{bits(v, X86_ISA_1)}")
            elif ptype == 0xc0000000:
                out.append(f"{name}:{bits(v, AARCH64_FEATURE_1)}")
            else:
                out.append(f"{name}:{hex(v)}")
        else:
            out.append(f"{name}:{data.hex()}")
    return out


def uvarint(b, pos):
    n = shift = 0
    while pos < len(b) and shift < 64:
        c = b[pos]
        pos += 1
        n |= (c & 0x7F) << shift
        if not c & 0x80:
            return n, pos
        shift += 7
    raise ValueError("bad varint")


def go_buildinfo(data):
    """(version, modinfo) from .go.buildinfo, for Go 1.18+ (inline strings); else ('', '')."""
    if len(data) < 32 or not data.startswith(b"\xff Go buildinf:"):
        return "", ""
    if not data[15] & 2:
        return "", ""     # pre-1.18: pointers into .data, not worth following
    v_len, pos = uvarint(data, 32)
    version = data[pos:pos + v_len]
    pos += v_len
    m_len, pos = uvarint(data, pos)
    mod = data[pos:pos + m_len]
    if len(mod) >= 33 and mod[-17:-16] == b"\n":   # 16-byte sentinels either side
        mod = mod[16:-16]
    return text(version), text(mod)


################################################################################
# One ELF object
################################################################################

def name_of(v, prefix=""):
    """pyelftools gives enum names as strings and unknown values as ints."""
    if isinstance(v, str):
        return v[len(prefix):] if prefix and v.startswith(prefix) else v
    return hex(v)


SECTION_FLAG_LETTERS = [(0x1, "W"), (0x2, "A"), (0x4, "X"), (0x10, "M"), (0x20, "S"),
                        (0x40, "I"), (0x80, "L"), (0x100, "O"), (0x200, "G"), (0x400, "T"),
                        (0x800, "C"), (0x80000000, "E")]
SHN_NAMES = {"SHN_UNDEF": "UND", "SHN_ABS": "ABS", "SHN_COMMON": "COMMON"}
DWARF_LANGUAGES = None


def dwarf_language(v):
    global DWARF_LANGUAGES
    if DWARF_LANGUAGES is None:
        from elftools.dwarf.enums import ENUM_DW_LANG
        DWARF_LANGUAGES = {code: name[8:] for name, code in ENUM_DW_LANG.items()}
    return DWARF_LANGUAGES.get(v, hex(v) if isinstance(v, int) else str(v))


def read_elf(sha, data, size, out):
    """Parse one ELF object and write its rows. Never raises."""
    row = {name: (b"" if ty.startswith("Fixed") else
                  [] if ty.startswith("Array") else
                  "" if ty == "String" else 0) for name, ty in SCHEMAS["elf"]}
    row.update(sha256=sha, size=size, truncated=len(data) < size)
    rows = {t: [] for t in ("sections", "segments", "dynamic", "symbols", "notes", "dwarf_units")}
    errors = []

    def fail(where, e):
        errors.append(f"{where}: {type(e).__name__}: {e}"[:500])

    signal.setitimer(signal.ITIMER_REAL, OBJECT_SECONDS)
    try:
        try:
            elf = ELFFile(io.BytesIO(data))
        except Exception as e:      # noqa: BLE001 - anything at all is a bad header
            fail("header", e)
            elf = None
        if elf is not None:
            _read_elf(elf, data, row, rows, fail)
    except Timeout as e:
        fail("time", e)
    except MemoryError as e:
        fail("memory", e)
    except RecursionError as e:
        fail("recursion", e)
    finally:
        signal.setitimer(signal.ITIMER_REAL, 0)
    row["error"] = "; ".join(errors)[:2000]
    out.write("elf", [row])
    for t, r in rows.items():
        out.write(t, r)


def _read_elf(elf, data, row, rows, fail):
    sha = row["sha256"]
    h = elf.header
    ident = h["e_ident"]
    little = elf.little_endian
    row.update(
        **{"class": elf.elfclass},
        byte_order="little" if little else "big",
        osabi=name_of(ident["EI_OSABI"], "ELFOSABI_"),
        abi_version=ident["EI_ABIVERSION"],
        type=name_of(h["e_type"], "ET_"),
        machine=name_of(h["e_machine"], "EM_"),
        flags=h["e_flags"], entry=h["e_entry"],
    )
    raw_machine = h["e_machine"]
    if isinstance(raw_machine, int):
        row["machine_code"] = raw_machine
    else:
        from elftools.elf.enums import ENUM_E_MACHINE
        row["machine_code"] = ENUM_E_MACHINE.get(raw_machine, 0)

    # Sections, one at a time, so that one bad header does not lose the rest.
    secs = []
    try:
        n = elf.num_sections()
    except Exception as e:      # noqa: BLE001
        fail("sections", e)
        n = 0
    row["sections"] = n
    for i in range(n):
        try:
            s = elf.get_section(i)
        except Exception as e:  # noqa: BLE001
            fail(f"section {i}", e)
            continue
        secs.append(s)
        fl = s["sh_flags"]
        rows["sections"].append(dict(
            sha256=sha, number=i, name=s.name, type=name_of(s["sh_type"], "SHT_"), flags=fl,
            flag_letters="".join(c for b, c in SECTION_FLAG_LETTERS if fl & b),
            address=s["sh_addr"], offset=s["sh_offset"], size=s["sh_size"],
            entry_size=s["sh_entsize"], alignment=s["sh_addralign"],
            link=s["sh_link"], info=s["sh_info"]))
    by_name = {}
    for s in secs:
        by_name.setdefault(s.name, s)
    row["stripped"] = not any(isinstance(s, SymbolTableSection) and s["sh_type"] == "SHT_SYMTAB"
                              for s in secs)
    row["debug_info"] = ".debug_info" in by_name or ".zdebug_info" in by_name

    # Segments
    has_relro = False
    try:
        nseg = elf.num_segments()
    except Exception as e:      # noqa: BLE001
        fail("segments", e)
        nseg = 0
    row["segments"] = nseg
    for i in range(nseg):
        try:
            g = elf.get_segment(i)
        except Exception as e:  # noqa: BLE001
            fail(f"segment {i}", e)
            continue
        pf = g["p_flags"]
        ptype = name_of(g["p_type"], "PT_")
        flags = ("R" if pf & 4 else "") + ("W" if pf & 2 else "") + ("X" if pf & 1 else "")
        names = []
        if g["p_type"] != "PT_NULL":
            for s in secs:
                try:
                    if s["sh_type"] != "SHT_NULL" and g.section_in_segment(s):
                        names.append(s.name)
                except Exception:   # noqa: BLE001
                    pass
        rows["segments"].append(dict(
            sha256=sha, number=i, type=ptype, flags=flags, offset=g["p_offset"],
            virtual_address=g["p_vaddr"], physical_address=g["p_paddr"],
            file_size=g["p_filesz"], memory_size=g["p_memsz"], alignment=g["p_align"],
            section_names=names))
        if ptype == "INTERP":
            off, sz = g["p_offset"], g["p_filesz"]
            row["interpreter"] = text(cstr(data[off:off + min(sz, 4096)]))
        elif ptype == "GNU_RELRO":
            has_relro = True
        elif ptype == "GNU_STACK":
            row["stack"] = flags

    # Dynamic section
    flags_1 = dt_flags = 0
    bind_now = textrel = False
    dyn = next((s for s in secs if isinstance(s, DynamicSection)), None)
    if dyn is not None:
        try:
            for i, t in enumerate(dyn.iter_tags()):
                tag = name_of(t.entry.d_tag, "DT_")
                val = t.entry.d_val
                s = ""
                for attr in ("needed", "soname", "rpath", "runpath", "sunw_filter"):
                    if hasattr(t, attr):
                        s = getattr(t, attr)
                        s = s if isinstance(s, str) else text(s)
                rows["dynamic"].append(dict(sha256=sha, number=i, tag=tag, value=val, string=s))
                if tag == "NEEDED":
                    row["needed"].append(s)
                elif tag == "SONAME":
                    row["soname"] = s
                elif tag == "RPATH":
                    row["rpath"] = s
                elif tag == "RUNPATH":
                    row["runpath"] = s
                elif tag == "FLAGS":
                    dt_flags = val
                elif tag == "FLAGS_1":
                    flags_1 = val
                elif tag == "BIND_NOW":
                    bind_now = True
                elif tag == "TEXTREL":
                    textrel = True
                elif tag == "NULL":
                    break
        except Exception as e:  # noqa: BLE001
            fail("dynamic", e)
    bind_now = bind_now or bool(dt_flags & 0x8) or bool(flags_1 & 0x1)
    row["bind_now"] = bind_now
    row["textrel"] = textrel or bool(dt_flags & 0x4)
    row["relro"] = ("full" if bind_now else "partial") if has_relro else "none"
    row["pie"] = row["type"] == "DYN" and (bool(flags_1 & 0x08000000)
                                          or (bool(row["interpreter"]) and not row["soname"]))

    # Symbol versions: index -> (name, hidden)
    versions = {}
    try:
        for s in secs:
            if isinstance(s, GNUVerNeedSection):
                for vn, auxes in s.iter_versions():
                    for a in auxes:
                        versions[a["vna_other"]] = a.name
                        row["version_needs"].append((vn.name, a.name))
            elif isinstance(s, GNUVerDefSection):
                for vd, auxes in s.iter_versions():
                    names = [a.name for a in auxes]
                    if names:
                        versions[vd["vd_ndx"]] = names[0]
                        if not vd["vd_flags"] & 0x1:          # VER_FLG_BASE is the soname
                            row["version_defs"].append(names[0])
    except Exception as e:      # noqa: BLE001
        fail("versions", e)
    versym = next((s for s in secs if isinstance(s, GNUVerSymSection)), None)

    # Symbols
    imports = exports = 0
    stack_protector = False
    fortified = set()
    for s in secs:
        if not isinstance(s, SymbolTableSection):
            continue
        table = s.name
        dynamic = s["sh_type"] == "SHT_DYNSYM"
        count = 0
        try:
            for i, sym in enumerate(s.iter_symbols()):
                count += 1
                shndx = sym["st_shndx"]
                if isinstance(shndx, str):
                    section = SHN_NAMES.get(shndx, shndx)
                elif 0 < shndx < len(secs):
                    section = secs[shndx].name
                else:
                    section = str(shndx)
                version, hidden = "", False
                if dynamic and versym is not None and i > 0:
                    try:
                        ndx = versym.get_symbol(i)["ndx"]
                        if isinstance(ndx, int):
                            hidden = bool(ndx & 0x8000)
                            version = versions.get(ndx & 0x7FFF, "")
                    except Exception:   # noqa: BLE001
                        pass
                name = sym.name
                bind = name_of(sym["st_info"]["bind"], "STB_")
                rows["symbols"].append(dict(
                    sha256=sha, table=table, number=i, name=name, value=sym["st_value"],
                    size=sym["st_size"], type=name_of(sym["st_info"]["type"], "STT_"),
                    bind=bind, visibility=name_of(sym["st_other"]["visibility"], "STV_"),
                    section=section, version=version, version_hidden=hidden))
                if i == 0:
                    continue
                undefined = section == "UND"
                if undefined and name in ("__stack_chk_fail", "__stack_chk_guard"):
                    stack_protector = True
                if undefined and name.startswith("__") and name.endswith("_chk"):
                    fortified.add(name)
                if dynamic:
                    if undefined:
                        imports += 1
                    elif bind in ("GLOBAL", "WEAK", "GNU_UNIQUE"):
                        exports += 1
        except Exception as e:  # noqa: BLE001
            fail(f"symbols {table}", e)
        if dynamic:
            row["dynamic_symbols"] += max(count - 1, 0)
        else:
            row["static_symbols"] += max(count - 1, 0)
    row.update(imports=imports, exports=exports, stack_protector=stack_protector,
               fortified=sorted(fortified))

    # Notes, .comment, debug links, Go - from the raw section bytes.
    for s in secs:
        try:
            if s["sh_type"] == "SHT_NOBITS":
                continue
            off, sz = s["sh_offset"], s["sh_size"]
            if isinstance(s, NoteSection) or s["sh_type"] == "SHT_NOTE":
                body = data[off:off + sz]
                for i, (owner, ntype, desc) in enumerate(
                        parse_notes(body, little, s["sh_addralign"])):
                    rows["notes"].append(dict(sha256=sha, section=s.name, number=i, owner=owner,
                                              type=ntype, description=desc))
                    if owner == "GNU" and ntype == 3:
                        row["build_id"] = desc.hex()
                    elif owner == "GNU" and ntype == 1 and len(desc) >= 16:
                        os_, a, b, c = struct.unpack("<IIII" if little else ">IIII", desc[:16])
                        row["abi_tag"] = (f"{ {0: 'Linux', 1: 'Hurd', 2: 'Solaris', 3: 'FreeBSD'}.get(os_, os_)}"
                                          f" {a}.{b}.{c}")
                    elif owner == "GNU" and ntype == 5:
                        row["properties"] += gnu_properties(desc, little, elf.elfclass)
                    elif owner == "FDO" and ntype == 0xcafe1a7e:
                        row["package_note"] = text(cstr(desc))
            elif s.name == ".comment":
                row["comment"] = [text(x) for x in data[off:off + sz].split(b"\0") if x][:100]
            elif s.name == ".gnu_debuglink":
                row["debuglink"] = text(cstr(data[off:off + min(sz, 4096)]))
            elif s.name == ".gnu_debugaltlink":
                row["debugaltlink"] = text(cstr(data[off:off + min(sz, 4096)]))
            elif s.name == ".go.buildinfo":
                row["go_version"], row["go_modinfo"] = go_buildinfo(data[off:off + min(sz, 1 << 20)])
        except Exception as e:  # noqa: BLE001
            fail(f"section {s.name}", e)

    # DWARF: one row per compilation unit, from its top DIE. Last, because it is the slowest
    # part and the one most likely to run out of time - everything above is already kept.
    if row["debug_info"] and os.environ.get("ELF_DWARF", "1") == "1":
        try:
            dwarf = elf.get_dwarf_info()
            for n, cu in enumerate(dwarf.iter_CUs()):
                if n >= MAX_DWARF_UNITS:
                    fail("dwarf", f"stopped after {MAX_DWARF_UNITS} units")
                    break
                top = cu.get_top_DIE()
                # dwz's partial units are DIEs shared between units, imported by them - not
                # compilation units of their own.
                if top.tag == "DW_TAG_partial_unit":
                    continue
                a = top.attributes

                def sval(k):
                    # A string in the dwz companion file (DW_FORM_GNU_strp_alt) arrives as its
                    # offset there; that file is another package's, so the string is unknown.
                    v = a[k].value if k in a else b""
                    return text(v) if isinstance(v, bytes) else ""
                lang = a["DW_AT_language"].value if "DW_AT_language" in a else None
                rows["dwarf_units"].append(dict(
                    sha256=sha, offset=cu.cu_offset, version=cu["version"],
                    tag=name_of(top.tag, "DW_TAG_"),
                    address_size=cu["address_size"], name=sval("DW_AT_name"),
                    directory=sval("DW_AT_comp_dir"), producer=sval("DW_AT_producer"),
                    language="" if lang is None else dwarf_language(lang)))
        except (Timeout, MemoryError, RecursionError):
            raise
        except Exception as e:  # noqa: BLE001
            fail("dwarf", e)


################################################################################
# Containers
################################################################################

AR_LONG = re.compile(rb"^/(\d+)")


def ar_members(data):
    """Yield (index, name, offset, size, mtime, uid, gid, mode, error) for a GNU/BSD ar file."""
    pos, longnames, idx = 8, b"", 0
    while pos < len(data) and idx < MAX_AR_MEMBERS:
        if pos + 60 > len(data):
            yield idx, "", pos, 0, 0, 0, 0, 0, "truncated header"
            return
        h = data[pos:pos + 60]
        if h[58:60] != b"`\n":
            yield idx, "", pos, 0, 0, 0, 0, 0, "bad header magic"
            return

        def num(b, base=10):
            b = b.strip()
            return int(b, base) if b else 0
        try:
            name = h[0:16].rstrip(b" ")
            mtime, uid, gid = num(h[16:28]), num(h[28:34]), num(h[34:40])
            mode, size = num(h[40:48], 8), num(h[48:58])
        except ValueError:
            yield idx, "", pos, 0, 0, 0, 0, 0, "bad header field"
            return
        start = pos + 60
        if min(mtime, uid, gid, mode, size) < 0:      # int() takes a sign; ar fields have none
            yield idx, text(name), start, 0, 0, 0, 0, 0, "negative header field"
            return
        if start + size > len(data):
            yield idx, text(name), start, size, mtime, uid, gid, mode, "member runs past the end"
            return
        if name == b"//":
            longnames = data[start:start + size]
            yield idx, "//", start, size, mtime, uid, gid, mode, ""
        elif name.startswith(b"#1/"):                   # BSD: the name leads the data
            try:
                n = int(name[3:])
            except ValueError:
                n = 0
            n = min(max(n, 0), size)
            real = cstr(data[start:start + n])
            yield idx, text(real), start + n, size - n, mtime, uid, gid, mode, ""
        else:
            m = AR_LONG.match(name)
            if m and name not in (b"/", b"/SYM64/"):
                off = int(m.group(1))
                end = longnames.find(b"\n", off)
                real = longnames[off:end if end >= 0 else len(longnames)].rstrip(b"/")
            else:
                real = name[:-1] if name.endswith(b"/") and name not in (b"/", b"/SYM64/") else name
            yield idx, text(real), start, size, mtime, uid, gid, mode, ""
        idx += 1
        pos = start + size + (size & 1)


class Known:
    """The objects already in the tables: a file of raw 32-byte SHA-256s in ascending order,
    searched in place through mmap. Millions of them, and eight parsers at once - as a file in
    the page cache they are 32 bytes each, once, where eight Python sets would be gigabytes."""

    def __init__(self, path):
        self.m, self.n = None, 0
        if path and os.path.getsize(path):
            with open(path, "rb") as f:
                self.m = mmap.mmap(f.fileno(), 0, access=mmap.ACCESS_READ)
            if len(self.m) % 32:
                raise ValueError("--known is not a list of 32-byte hashes")
            self.n = len(self.m) // 32

    def __contains__(self, sha):
        lo, hi = 0, self.n
        while lo < hi:
            mid = (lo + hi) // 2
            v = self.m[mid * 32:mid * 32 + 32]
            if v < sha:
                lo = mid + 1
            elif v > sha:
                hi = mid
            else:
                return True
        return False


class Claims:
    def __init__(self, directory, chunk, known):
        self.dir, self.chunk = directory, chunk.encode()
        self.seen, self.known = set(), known

    def take(self, sha):
        """True if this chunk is the one that emits the object, and has not yet in this run.
        A claim this chunk made on an earlier, failed run is its own again; one it made a
        moment ago - the same .o twice in a chunk's archives - is not; and one an earlier run
        already wrote is nobody's."""
        if sha in self.seen or sha in self.known:
            return False
        self.seen.add(sha)
        return self._take(sha)

    def _take(self, sha):
        p = os.path.join(self.dir, sha.hex()[:2], sha.hex())
        try:
            fd = os.open(p, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o644)
        except FileNotFoundError:
            os.makedirs(os.path.dirname(p), exist_ok=True)
            return self._take(sha)
        except FileExistsError:
            with open(p, "rb") as f:
                return f.read() == self.chunk
        with os.fdopen(fd, "wb") as f:
            f.write(self.chunk)
        return True


def member_kind(b):
    if b.startswith(b"\x7fELF"):
        return "elf"
    if b.startswith(b"BC\xc0\xde") or b.startswith(b"\xde\xc0\x17\x0b"):
        return "llvm_bitcode"
    return "other"


def handle(sha, size, kind, content, out, claims):
    if kind == "elf":
        if claims.take(sha):
            read_elf(sha, content, size, out)
        return
    rows = []
    if kind == "ar":
        if not content.startswith(b"!<arch>\n"):
            return
        for idx, name, off, sz, mtime, uid, gid, mode, err in ar_members(content):
            body = content[off:off + sz] if not err else b""
            msha = hashlib.sha256(body).digest() if body else b"\0" * 32
            mk = member_kind(body) if body else "error" if err else "other"
            if name in ("/", "/SYM64/", "//", "__.SYMDEF", "__.SYMDEF SORTED"):
                mk = "index"
            rows.append(dict(container_sha256=sha, container="ar", number=idx, name=name,
                             offset=off, size=sz, mtime=mtime, uid=uid, gid=gid, mode=mode,
                             kind=mk, sha256=msha, error=err))
            if mk == "elf" and claims.take(msha):
                read_elf(msha, body, len(body), out)
    elif kind == "xz":
        err, body = "", b""
        try:
            d = lzma.LZMADecompressor(format=lzma.FORMAT_XZ, memlimit=256 << 20)
            body = d.decompress(content, max_length=MAX_OBJECT_BYTES + 1)
            if len(body) > MAX_OBJECT_BYTES:
                err, body = "decompresses past 1 GiB", b""
        except (lzma.LZMAError, MemoryError) as e:
            err = f"{type(e).__name__}: {e}"[:500]
        msha = hashlib.sha256(body).digest() if body else b"\0" * 32
        mk = member_kind(body) if body else "error"
        rows.append(dict(container_sha256=sha, container="xz", number=0, name="", offset=0,
                         size=len(body), mtime=0, uid=0, gid=0, mode=0, kind=mk, sha256=msha,
                         error=err))
        if mk == "elf" and claims.take(msha):
            read_elf(msha, body, len(body), out)
    out.write("archive_members", rows)


################################################################################
# Input
################################################################################

def read_exact(f, n):
    b = f.read(n)
    if len(b) != n:
        raise EOFError(f"wanted {n} bytes, got {len(b)}")
    return b


def read_varint(f):
    n = shift = 0
    while True:
        c = f.read(1)
        if not c:
            return None if shift == 0 else _eof()
        n |= (c[0] & 0x7F) << shift
        if not c[0] & 0x80:
            return n
        shift += 7


def _eof():
    raise EOFError("stream ends inside a varint")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", required=True)
    ap.add_argument("--claims", required=True)
    ap.add_argument("--chunk", required=True)
    ap.add_argument("--lib")
    ap.add_argument("--known")
    args = ap.parse_args()
    signal.signal(signal.SIGALRM, _alarm)
    sys.setrecursionlimit(5000)
    out = Out(args.out)
    claims = Claims(args.claims, args.chunk, Known(args.known))
    inp = sys.stdin.buffer
    inputs = 0
    while True:
        first = inp.read(32)
        if not first:
            break
        if len(first) != 32:
            raise EOFError("stream ends inside a row")
        size = struct.unpack("<Q", read_exact(inp, 8))[0]
        kind = read_exact(inp, read_varint(inp)).decode()
        content = read_exact(inp, read_varint(inp))
        handle(first, size, kind, content, out, claims)
        inputs += 1
    out.close()
    with open(os.path.join(args.out, "summary.json"), "w") as f:
        json.dump({"inputs": inputs, "rows": out.counts}, f)


if __name__ == "__main__":
    main()
