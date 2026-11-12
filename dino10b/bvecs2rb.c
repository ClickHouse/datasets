/* Turn a .bvecs stream into ClickHouse RowBinary: UInt64 (or UInt32) id, then Array(UInt8).
 *
 *     bvecs2rb <first id> [32]   < chunk_0000.bvecs
 *
 * .bvecs is the format the ANN benchmarks have used since SIFT1B: each record is a
 * little-endian int32 giving the dimension, then that many bytes. Here the dimension is 1024
 * on every record, so a record is 1,028 bytes and the file is a flat array of them - which is
 * why the loader can give a chunk's vectors their global ids by counting rather than by
 * reading anything.
 *
 * RowBinary wants the id first, then the array as a varint length followed by the elements.
 * 1024 is two varint bytes, so a row out is 1,034 bytes against 1,028 in.
 *
 * The second argument makes the id a UInt32 instead - the queries and the training split are
 * small enough for one, and their tables declare it.
 */
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define DIM 1024
#define REC (4 + DIM)
#define BATCH 512

int main(int argc, char **argv) {
    unsigned long long id = argc > 1 ? strtoull(argv[1], NULL, 10) : 0;
    int narrow = argc > 2 && strcmp(argv[2], "32") == 0;

    static unsigned char in[REC * BATCH];
    static unsigned char out[(8 + 2 + DIM) * BATCH];
    unsigned long long n = 0;
    size_t carry = 0;

    for (;;) {
        size_t got = fread(in + carry, 1, sizeof in - carry, stdin);
        if (got == 0 && carry == 0) break;
        size_t have = carry + got, used = 0, o = 0;
        while (have - used >= REC) {
            const unsigned char *r = in + used;
            int dim = (int)(r[0] | (r[1] << 8) | (r[2] << 16) | ((unsigned)r[3] << 24));
            if (dim != DIM) {
                fprintf(stderr, "record %llu has dimension %d, not %d\n", n, dim, DIM);
                return 1;
            }
            if (narrow) { uint32_t v = (uint32_t)id; memcpy(out + o, &v, 4); o += 4; }
            else        { uint64_t v = (uint64_t)id; memcpy(out + o, &v, 8); o += 8; }
            out[o++] = 0x80;            /* varint 1024 */
            out[o++] = 0x08;
            memcpy(out + o, r + 4, DIM); o += DIM;
            used += REC; id++; n++;
        }
        if (o && fwrite(out, 1, o, stdout) != o) { perror("write"); return 1; }
        carry = have - used;
        memmove(in, in + used, carry);
        if (got == 0) break;
    }
    if (carry) { fprintf(stderr, "%zu trailing bytes, not a whole record\n", carry); return 1; }
    fprintf(stderr, "%llu\n", n);
    return 0;
}
