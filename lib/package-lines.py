#!/usr/bin/env python3
"""Turn a source archive into one JSON row per line of every text file in it.

    package-lines.py --package dplyr --version 1.1.4 --files-out files.jsonl pkg.tar.gz > lines.jsonl
    package-lines.py --package x --version 1.0 --strip-components 1 - < pkg.tar.gz > lines.jsonl

Written once for every ecosystem in this collection: CRAN tarballs, crates, gems, npm tgz and
PyPI sdists are all tar archives with a single top-level directory, and the only thing that
differs is where the name and version come from. Zip is handled too, for the registries that
publish wheels and nothing else.

Two streams come out, because they answer different questions. Lines are the corpus. The file
rows are the inventory - they are the only record of what was *not* turned into lines, which is
the first thing anyone will ask about a code dataset. A binary blob, a 40 MB generated parser, a
file that is not valid UTF-8: each of those gets a file row saying so and no line rows.

WHAT COUNTS AS TEXT, AND WHY IT IS NOT `file`.
Running libmagic over a hundred million files costs more than reading them. The test here is the
one that actually matters for a line-oriented corpus: decode as UTF-8, and reject anything
holding a NUL byte. A NUL is what separates every binary format from every source file, and a
decode failure means the content cannot be stored in a String column without lying about it.
Latin-1 source files do exist and are lost by this; they are rare enough, and recorded as
`not_utf8` rather than silently dropped.

Line endings are stripped, CRLF included, and nothing else is touched - no trimming, no tab
expansion. A line of code is what is between the terminators.
"""
import argparse
import bz2
import shutil
import subprocess
import tempfile
import threading
import gzip
import io
import lzma
import json
import os
import sys
import tarfile
import zipfile

# Files above this are recorded and skipped. The cap is not about disk - it is that a single
# generated file of a million lines is not code anybody wants to read, and it would be a tenth of
# a small package's row count on its own.
DEFAULT_MAX_BYTES = 1 << 20

# Extension -> language. Deliberately short: it covers what the ecosystems in this collection
# actually ship, and anything unknown gets an empty string rather than a guess.
LANGUAGES = {
    "r": "R", "rd": "Rd", "rmd": "R Markdown", "rnw": "Sweave",
    "py": "Python", "pyx": "Cython", "pyi": "Python",
    "js": "JavaScript", "mjs": "JavaScript", "cjs": "JavaScript", "jsx": "JavaScript",
    "ts": "TypeScript", "tsx": "TypeScript", "coffee": "CoffeeScript",
    "rb": "Ruby", "rake": "Ruby", "gemspec": "Ruby", "erb": "ERB",
    "rs": "Rust", "go": "Go", "java": "Java", "kt": "Kotlin", "scala": "Scala",
    "c": "C", "h": "C", "cc": "C++", "cpp": "C++", "cxx": "C++", "hpp": "C++", "hh": "C++",
    "m": "Objective-C", "mm": "Objective-C++", "swift": "Swift",
    "pl": "Perl", "pm": "Perl", "pod": "POD", "t": "Perl",
    "php": "PHP", "lua": "Lua", "jl": "Julia", "ml": "OCaml",
    # Haskell's family. `hsc` and `chs` are Haskell with C bindings woven in, run through
    # hsc2hs and c2hs before the compiler sees them; `hs-boot` is a Haskell interface written
    # by hand to break a module cycle. All three are Haskell to read. `lhs` is not: it is a
    # document with the code indented into it, so most of its lines are prose.
    "hs": "Haskell", "hsc": "Haskell", "chs": "Haskell", "hs-boot": "Haskell",
    "lhs": "Literate Haskell", "cabal": "Cabal", "idr": "Idris",
    "ex": "Elixir", "exs": "Elixir", "erl": "Erlang", "clj": "Clojure",
    "sh": "Shell", "bash": "Shell", "zsh": "Shell", "fish": "Shell",
    "ps1": "PowerShell", "bat": "Batch", "cmd": "Batch",
    "sql": "SQL", "html": "HTML", "htm": "HTML", "css": "CSS", "scss": "SCSS", "less": "Less",
    "xml": "XML", "json": "JSON", "yaml": "YAML", "yml": "YAML", "toml": "TOML", "ini": "INI",
    "md": "Markdown", "rst": "reStructuredText", "tex": "TeX", "txt": "Text",
    "cmake": "CMake", "mk": "Make", "makefile": "Make", "dockerfile": "Dockerfile",
    "f": "Fortran", "f90": "Fortran", "f95": "Fortran", "for": "Fortran",
    "asm": "Assembly", "s": "Assembly", "proto": "Protocol Buffers", "graphql": "GraphQL",
    "vim": "Vim script", "el": "Emacs Lisp", "lisp": "Lisp", "scm": "Scheme",
    "dart": "Dart", "nim": "Nim", "zig": "Zig", "v": "V", "cs": "C#", "fs": "F#", "vb": "Visual Basic",
    # Gentoo's two. Both are bash, and both are named apart from it because the whole point of
    # the gentoo dataset is to count them: an ebuild is one package's recipe, an eclass is the
    # shared build logic several thousand of them inherit.
    "ebuild": "Ebuild", "eclass": "Eclass",
    # Arch's. `.install` is a bash hook script that runs around installation; a file named
    # exactly `install` is still the documentation file NAMES maps to Text, because the
    # whole-name table is consulted first.
    "srcinfo": "SRCINFO", "install": "Shell",
}
# Whole-name matches, for the files that carry their type in the name and not an extension.
NAMES = {
    "makefile": "Make", "gnumakefile": "Make", "dockerfile": "Dockerfile",
    "rakefile": "Ruby", "gemfile": "Ruby", "vagrantfile": "Ruby", "guardfile": "Ruby",
    "cmakelists.txt": "CMake", "configure": "Shell", "configure.ac": "M4", "configure.in": "M4",
    "description": "DCF", "namespace": "R", "license": "Text", "licence": "Text",
    "readme": "Text", "news": "Text", "copying": "Text", "install": "Text", "authors": "Text",
    "pkgbuild": "PKGBUILD", ".srcinfo": "SRCINFO", "apkbuild": "APKBUILD",
}


def language_of(path):
    base = os.path.basename(path).lower()
    if base in NAMES:
        return NAMES[base]
    _, _, ext = base.rpartition(".")
    if ext and ext != base:
        return LANGUAGES.get(ext, "")
    return NAMES.get(base, "")


def safe_path(path):
    """Make a member name safe to write as UTF-8.

    tarfile decodes member names with `surrogateescape`, so a tarball holding a filename that is
    not valid UTF-8 - Latin-1 accents, Shift-JIS, a stray 0xED - comes back as a str containing
    lone surrogates. Those are not encodable: writing one to a UTF-8 file raises
    `UnicodeEncodeError: surrogates not allowed`, which is how Debian's chunk 9 died 800 packages
    into a load. Round-tripping through the original bytes with `replace` puts U+FFFD where each
    undecodable byte was, which is honest about what the archive actually contains.
    """
    if not path:
        return path
    try:
        path.encode("utf-8")
    except UnicodeEncodeError:
        return path.encode("utf-8", "surrogateescape").decode("utf-8", "replace")
    return path


class Wrapper:
    """Strips the directory an archive wraps itself in - IF it wraps itself in one.

    The convention is `Dist-1.00/lib/Foo.pm`, and dropping that leading component is what
    `tar --strip-components=1` does and what every consumer expects to see. The convention is
    not universal: 46 CPAN distributions put their files at the top level with no wrapper at
    all, one of them named, helpfully, Acme-Testing-BadPackages-WithoutRootdir. Stripping a
    component there turns every path into the empty string and deletes the whole archive -
    silently, with no error, because an empty path just gets skipped.

    So the first member decides for the archive. No slash in it means no wrapper and nothing is
    stripped; a slash makes its first component the candidate, and only members that start with
    it lose it. One pass, no lookahead, which is what a streaming reader can afford.

    The first member is not always a real one. An archive rolled up on a Mac can begin with an
    APPLEDOUBLE entry - `./._Dist-1.00`, a 244-byte resource fork for the directory itself -
    which has no slash and would decide "no wrapper" for an archive that plainly has one.
    Hackage's BirdPP-1.1 is exactly that, and all ten of its paths kept their `BirdPP-1.1/`.
    So the decision skips any member whose own name begins with `._`, and the pax and GNU
    long-name pseudo-entries beside them; those are metadata, never source, and they are let
    through to be classified as binary like anything else.
    """

    IGNORED = ("._", "PaxHeader", "@PaxHeader", "@LongLink", "__MACOSX")

    @classmethod
    def _is_metadata(cls, name):
        """Is this single path COMPONENT packaging metadata rather than content?"""
        return name.startswith(cls.IGNORED)

    def __init__(self, components=1):
        self.enabled = components > 0
        self.prefix = None
        self.decided = False

    def __call__(self, path):
        path = safe_path(path)
        # `tar c .` writes every member as `./Dist-1.00/lib/Foo.pm`. That leading `./` is not a
        # directory, but it looks like one: taken as the wrapper it gets stripped INSTEAD of the
        # real wrapper, and the archive keeps a `Dist-1.00/` on every path. 192 CPAN
        # distributions came out that way, xmltv and jQuery among them. Normalise it off before
        # anything looks at the path - including when stripping is disabled, since a caller that
        # wants paths verbatim still does not want `./` on half of them.
        while path.startswith("./"):
            path = path[2:]
        if path in (".", ""):
            return ""
        if not self.enabled:
            return path
        if not self.decided:
            head, sep, _ = path.partition("/")
            # What decides is the FIRST COMPONENT, and only if that component is content.
            #
            # `Dist-1.00/._README` names the same wrapper a real file would, so it may decide.
            # `__MACOSX/._Dist-1.00` must not: macOS Finder's "Compress" puts its AppleDouble
            # sidecars in a top-level `__MACOSX/` beside the real directory, so taking its
            # first component strips `__MACOSX/` and leaves the real wrapper on every file.
            # PyPI's gorilla-llm-0.0.1 is that archive - a zip named .tar.gz, at that.
            # And `._Dist-1.00` with no slash must not conclude the archive is flat.
            if sep and not self._is_metadata(head):
                self.prefix = head + "/"
                self.decided = True
            elif not sep and not self._is_metadata(path):
                self.prefix = None
                self.decided = True
        if self.prefix and path.startswith(self.prefix):
            return path[len(self.prefix):]
        return path


def strip(path, n):
    """One-shot form, for callers that handle a single archive and nothing else."""
    return Wrapper(n)(path)


# Suffix -> the module that decompresses it. tarfile's own `r|*` is deliberately not used.
#
# Its `_Stream` class decompresses only the FIRST stream of a multi-stream file, and then every
# later read raises `StreamError: End of stream already reached`. pbzip2 writes multi-stream
# bzip2 as a matter of course, so this is not a corner case: seventeen Debian source packages
# failed that way before it was noticed, all of them .tar.bz2, and Debian ships 1,722 of those.
# bz2.BZ2File, gzip.GzipFile and lzma.LZMAFile all handle multi-stream correctly and all read
# forward-only, so the archive still never lands anywhere.
class _Prefixed:
    """A forward-only reader that returns `head` before the rest of `f` - for a sniffed stream."""

    def __init__(self, head, f):
        self.head, self.f = head, f

    def read(self, n=-1):
        if not self.head:
            return self.f.read(n)
        if n is None or n < 0:
            out, self.head = self.head + self.f.read(), b""
            return out
        out, self.head = self.head[:n], self.head[n:]
        if len(out) < n:
            out += self.f.read(n - len(out))
        return out


class _Lzw:
    """`compress` (.Z) data, decompressed by gzip(1) in a pipe, still forward-only.

    Python has no LZW decoder, and the 1990s archive ships .Z data under a .gz name: potato's
    nslint, pcal and satan tarballs are `compress'd data 16 bits` called .orig.tar.gz, with the
    index's MD5. GNU gzip reads both formats, which is why nobody noticed, and why it is the tool.
    """

    def __init__(self, head, f):
        self.p = subprocess.Popen(["gzip", "-dc"], stdin=subprocess.PIPE, stdout=subprocess.PIPE)
        self.error = None

        def feed():
            try:
                self.p.stdin.write(head)
                while True:
                    b = f.read(1 << 20)
                    if not b:
                        break
                    self.p.stdin.write(b)
            except Exception as e:                   # noqa: BLE001 - surfaced on the last read
                self.error = e
            finally:
                try:
                    self.p.stdin.close()
                except OSError:
                    pass

        self.t = threading.Thread(target=feed, daemon=True)
        self.t.start()

    def read(self, n=-1):
        b = self.p.stdout.read(n)
        if not b:
            self.t.join()
            rc = self.p.wait()
            if self.error or rc != 0:
                raise OSError("gzip -dc of LZW data failed (exit %s): %s" % (rc, self.error))
        return b


def _gunzip(f):
    """gzip, or LZW under a gzip name - told apart by the magic, without seeking."""
    head = f.read(2)
    if head == b"\x1f\x9d":
        return _Lzw(head, f)
    return gzip.GzipFile(fileobj=_Prefixed(head, f))


DECOMPRESSORS = {
    "gz": _gunzip,
    "tgz": _gunzip,
    "z": lambda f: _Lzw(b"", f),
    "bz2": lambda f: bz2.BZ2File(f),
    "xz": lambda f: lzma.LZMAFile(f),
    "lzma": lambda f: lzma.LZMAFile(f),
}


def compression_of(name):
    """Which decompressor a filename calls for, or '' for an uncompressed tar."""
    ext = name.rsplit(".", 1)[-1].lower() if "." in name else ""
    return ext if ext in DECOMPRESSORS else ""


def members(archive, max_bytes=None, allow_zip=True, compression=None):
    """(path, size, data) for every regular file in a tar or zip, without extracting to disk.

    `data` is None for a member larger than max_bytes - it is never read. That matters more than
    it looks: Debian's source archive has 54 files over 300 MB and texlive-extra is a 3.3 GB
    tarball, so a worker that reads every member before deciding whether it wants it needs
    gigabytes of memory to skip something it was always going to skip.

    allow_zip=False skips the zip sniff, which needs to seek. Pass it when `archive` is an HTTP
    response being streamed - a tar can be read forward-only, and that is how a 3 GB archive goes
    past without ever being 3 GB anywhere.
    """
    if allow_zip and zipfile.is_zipfile(archive):
        with zipfile.ZipFile(archive) as z:
            for info in z.infolist():
                if info.is_dir():
                    continue
                if max_bytes is not None and info.file_size > max_bytes:
                    yield info.filename, info.file_size, None
                    continue
                yield info.filename, info.file_size, z.read(info)
        return
    if allow_zip and hasattr(archive, "seek"):
        archive.seek(0)
    # Decompress with the dedicated module when the caller knows the format, and let tarfile
    # sniff only when it does not. Streaming either way: one pass, no seeking back.
    stream, mode = archive, "r|*"
    if compression:
        stream, mode = DECOMPRESSORS[compression](archive), "r|"
    with tarfile.open(fileobj=stream, mode=mode) as t:
        for info in t:
            if not info.isfile():
                continue
            if max_bytes is not None and info.size > max_bytes:
                yield info.name, info.size, None
                continue
            f = t.extractfile(info)
            if f is None:
                continue
            yield info.name, info.size, f.read()


# How much JSON a worker may hold before it spills. THE NUMBER THAT STOPS THE OOM KILLER.
#
# The first version of the Debian loader built a whole source package's rows in memory and handed
# them back through `pool.map`, which also holds every finished result until the one before it
# has been consumed. Debian has source packages whose text expands to tens of gigabytes of
# JSONEachRow - linux, chromium, libreoffice - so six workers plus a queue of finished giants is
# bounded by nothing. Chunk 52 was Killed after 977 million lines.
FLUSH_BYTES = 8 << 20


class Sink:
    """The two output files, shared by every worker, written under one lock.

    Writes arrive in whatever order the workers finish, which does not matter: ClickHouse sorts
    by the table's key on insert, and these are JSONEachRow rows with every key on them.
    """

    def __init__(self, lines_path, files_path):
        # errors="replace" is insurance, not the fix: safe_path() already repairs the member
        # names that are not valid UTF-8. But a chunk dying on one unencodable character after
        # downloading a gigabyte is a bad trade, and a replacement character in a path is a far
        # better outcome than losing the chunk.
        self.lines = open(lines_path, "w", encoding="utf-8", errors="replace")
        self.files = open(files_path, "w", encoding="utf-8", errors="replace")
        self.lock = threading.Lock()

    def write(self, lines_text, files_text):
        with self.lock:
            if lines_text:
                self.lines.write(lines_text)
            if files_text:
                self.files.write(files_text)

    def write_streams(self, lines_fh, files_fh):
        with self.lock:
            shutil.copyfileobj(lines_fh, self.lines)
            shutil.copyfileobj(files_fh, self.files)

    def close(self):
        self.lines.close()
        self.files.close()


class Buffer:
    """One package's rows, bounded in memory and ALL-OR-NOTHING into the Sink.

    Both halves of that matter and they pull against each other. Holding a whole source package
    in memory is what the OOM killer objected to; writing it to the shared output as it goes is
    what left robotraconteur half loaded when the connection reset in the middle of its upstream
    tarball - 923 files of 1,783, no error that the resume could act on, because the chunk it was
    in still succeeded.

    So the overflow goes to a temporary file of this package's own, and nothing reaches the
    shared output until the package is finished. A package that fails is discarded whole and the
    resume refetches it, which is the behaviour the chunk-level atomicity was always assumed to
    give and did not.
    """

    def __init__(self, sink):
        self.sink = sink
        self.lines = []
        self.files = []
        self.size = 0
        self.spill_lines = None
        self.spill_files = None

    def _spill(self):
        if self.spill_lines is None:
            self.spill_lines = tempfile.TemporaryFile(mode="w+", encoding="utf-8",
                                                      errors="replace")
            self.spill_files = tempfile.TemporaryFile(mode="w+", encoding="utf-8",
                                                      errors="replace")
        self.spill_lines.write("".join(self.lines))
        self.spill_files.write("".join(self.files))
        self.lines = []
        self.files = []
        self.size = 0

    def add_line(self, text):
        self.lines.append(text)
        self.size += len(text)
        if self.size >= FLUSH_BYTES:
            self._spill()

    def add_file(self, text):
        self.files.append(text)
        self.size += len(text)

    def commit(self):
        """The package is complete: hand everything to the shared output, in one lock."""
        if self.spill_lines is None:
            self.sink.write("".join(self.lines), "".join(self.files))
        else:
            self._spill()
            self.spill_lines.seek(0)
            self.spill_files.seek(0)
            self.sink.write_streams(self.spill_lines, self.spill_files)
        self.discard()

    def discard(self):
        """The package failed: nothing of it reaches the output."""
        for fh in (self.spill_lines, self.spill_files):
            if fh is not None:
                fh.close()
        self.spill_lines = self.spill_files = None
        self.lines = []
        self.files = []
        self.size = 0


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("archive")
    ap.add_argument("--package", required=True)
    ap.add_argument("--version", default="")
    ap.add_argument("--files-out", default="")
    ap.add_argument("--strip-components", type=int, default=1)
    ap.add_argument("--max-bytes", type=int, default=DEFAULT_MAX_BYTES)
    a = ap.parse_args()

    fh = sys.stdin.buffer if a.archive == "-" else open(a.archive, "rb")
    if a.archive == "-":
        fh = io.BytesIO(fh.read())                       # zip detection needs to seek
    files_out = open(a.files_out, "w", encoding="utf-8") if a.files_out else None
    out = sys.stdout
    n_files = n_lines = 0

    try:
        wrapper = Wrapper(a.strip_components)
        for raw_path, size, data in members(fh, a.max_bytes):
            path = wrapper(raw_path)
            if not path or path.endswith("/"):
                continue
            row = {"package": a.package, "version": a.version, "path": path,
                   "size": int(size), "language": language_of(path),
                   "lines": 0, "skipped": ""}
            if data is None:
                row["skipped"] = "too_large"
            else:
                if b"\x00" in data:
                    row["skipped"] = "binary"
                else:
                    try:
                        text = data.decode("utf-8")
                    except UnicodeDecodeError:
                        row["skipped"] = "not_utf8"
                    else:
                        # splitlines() would also split on \v, \f, \x1c and U+2028, which appear
                        # inside string literals in real source and would invent lines that the
                        # file does not have. Only \n and \r\n end a line here.
                        text = text.replace("\r\n", "\n")
                        lines = text.split("\n")
                        if lines and lines[-1] == "":
                            lines.pop()
                        for i, line in enumerate(lines, 1):
                            out.write(json.dumps(
                                {"package": a.package, "version": a.version, "path": path,
                                 "line_number": i, "line": line},
                                ensure_ascii=False, separators=(",", ":")))
                            out.write("\n")
                        row["lines"] = len(lines)
                        n_lines += len(lines)
            n_files += 1
            if files_out:
                files_out.write(json.dumps(row, ensure_ascii=False, separators=(",", ":")) + "\n")
    finally:
        if files_out:
            files_out.close()
        if a.archive != "-":
            fh.close()
    print("%s %s: %d files, %d lines" % (a.package, a.version, n_files, n_lines), file=sys.stderr)


if __name__ == "__main__":
    main()
