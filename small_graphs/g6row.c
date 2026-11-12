/* Turn `paste`d graph6 and countg output into ClickHouse RowBinary.
 *
 * Input, one line per graph:
 *
 *     <graph6>\tGraph <i> : e d D cc c b r E g z Z T W k h a o
 *
 * which is what `paste <(geng ...) <(geng ... | countg -q -V -2 --e --d ...)` produces. geng's
 * output order is a function of its arguments alone, so running it twice and pasting the two
 * streams is deterministic; it also costs less than it sounds, because geng is about a tenth
 * of the time and countg is the rest.
 *
 * The graph6 string is decoded here rather than by countg, which does not emit it: the first
 * byte is n + 63 and the rest carry the upper triangle of the adjacency matrix six bits to a
 * character, most significant first. Bit k of that sequence is the edge (i, j) with
 * k = j(j-1)/2 + i, so for n <= 11 the whole graph is 55 bits and fits in a UInt64.
 */
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static unsigned char buf[1 << 16];
static size_t len;

static void flush(void) { fwrite(buf, 1, len, stdout); len = 0; }
static void need(size_t k) { if (len + k > sizeof buf) flush(); }
static void u8(unsigned v)  { need(1); buf[len++] = (unsigned char)v; }
static void u16(unsigned v) { need(2); buf[len++] = v & 255; buf[len++] = (v >> 8) & 255; }
static void u32(uint32_t v) { need(4); for (int i = 0; i < 4; i++) buf[len++] = (v >> (8*i)) & 255; }
static void u64(uint64_t v) { need(8); for (int i = 0; i < 8; i++) buf[len++] = (v >> (8*i)) & 255; }
static void str(const char *s, size_t n) {
    need(n + 10);
    size_t m = n;
    do { unsigned char b = m & 0x7F; m >>= 7; buf[len++] = b | (m ? 0x80 : 0); } while (m);
    memcpy(buf + len, s, n); len += n;
}
static void i8(long v) { need(1); buf[len++] = (unsigned char)(int8_t)v; }

int main(void) {
    char *line = NULL; size_t cap = 0; ssize_t got;
    long long count = 0;
    while ((got = getline(&line, &cap, stdin)) > 0) {
        char *tab = memchr(line, '\t', got);
        if (!tab) { fprintf(stderr, "no tab: %s", line); return 1; }
        size_t g6len = tab - line;
        int n = (unsigned char)line[0] - 63;
        if (n < 1 || n > 11) { fprintf(stderr, "bad n %d\n", n); return 1; }

        uint64_t code = 0;
        int bits = n * (n - 1) / 2, k = 0;
        for (size_t c = 1; c < g6len && k < bits; c++) {
            int v = (unsigned char)line[c] - 63;
            for (int t = 5; t >= 0 && k < bits; t--, k++)
                if (v & (1 << t)) code |= (uint64_t)1 << k;
        }

        /* "Graph <i> : " then seventeen integers, in the order the keys were given. */
        char *p = strchr(tab, ':');
        if (!p) { fprintf(stderr, "no colon: %s", line); return 1; }
        p++;
        long v[17];
        for (int i = 0; i < 17; i++) v[i] = strtol(p, &p, 10);

        u8(n); u64(code); str(line, g6len);
        u8(v[0]);                         /* edges */
        u8(v[1]); u8(v[2]);               /* min, max degree */
        u8(v[3]); u8(v[4]);               /* components, connectivity */
        u8(v[5]); u8(v[6]); u8(v[7]);     /* bipartite, regular, eulerian */
        u8(v[8]);                         /* girth */
        i8(v[9]); i8(v[10]);              /* radius, diameter (-1 when disconnected) */
        u16(v[11]); u16(v[12]);           /* triangles, 4-cycles */
        u8(v[13]); u8(v[14]);             /* max clique, max independent set */
        u32((uint32_t)v[15]); u8(v[16]);  /* automorphisms, orbits */
        count++;
    }
    flush();
    fprintf(stderr, "%lld\n", count);
    return 0;
}
