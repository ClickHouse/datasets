/* Integrate each published periodic orbit over exactly one period and emit the trajectory.
 *
 * Reads the catalogue as TSV on stdin: id, m1..m3, nine initial coordinates, nine initial
 * velocities, period. Writes the sampled trajectory to stdout as ClickHouse RowBinary -
 * UInt32 orbit_id, UInt8 body, UInt16 step, then x, y, z, vx, vy, vz as Float64 - and one
 * summary line per orbit to the file named by argv[1].
 *
 * Why C and not scipy: a billion right-hand-side evaluations is not a thing to do from Python.
 * This does the whole catalogue in minutes.
 *
 * Dormand-Prince 5(4) with adaptive steps, clamped so that a step never crosses an output
 * time. The alternative - a dense-output formula - would be a little faster and a lot more
 * code to get wrong; landing exactly on the sample times is cheap because the samples are
 * far apart compared with the steps.
 *
 * Nothing is softened. These orbits are collisionless by construction, the free-fall family
 * passes close, and the step controller is what handles it. The honest measure of whether it
 * worked is in the summary: the relative energy drift over the period, and how far the state
 * at t = T is from the state at t = 0. For an orbit that really is periodic and really was
 * published to full precision, both are tiny; where they are not, it is almost always the
 * published initial condition that ran out of digits rather than this.
 */
#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define N 18            /* nine coordinates and nine velocities */
#define STEPS 1024      /* samples per period; step 0 and step 1024 are both emitted */

static double RTOL = 1e-12, ATOL = 1e-14;

/* An orbit whose energy moved by more than this is retried at a hundredth of the tolerance,
 * twice. It is worth doing: 408 of the 148,137 need it, and for most of them a smaller step is
 * the whole problem - one of the two that diverge outright comes back from a relative energy
 * drift of 7e7 to 4e-3. The trajectory is therefore buffered rather than streamed, so that
 * only the best attempt is emitted. */
#define RETRY_ABOVE 1e-6
#define ATTEMPTS 3
/* A hard stop, so that a pathological orbit at a sub-epsilon tolerance cannot run forever.
 * The worst orbit in the catalogue takes 380,000 steps; this is two orders of magnitude of
 * headroom and has never been reached. */
#define MAX_STEPS 50000000L

static void deriv(const double m[3], const double *y, double *dy) {
    memcpy(dy, y + 9, 9 * sizeof(double));
    memset(dy + 9, 0, 9 * sizeof(double));
    for (int i = 0; i < 3; i++)
        for (int j = i + 1; j < 3; j++) {
            double d[3], r2 = 0;
            for (int k = 0; k < 3; k++) { d[k] = y[3*j+k] - y[3*i+k]; r2 += d[k] * d[k]; }
            double inv = 1.0 / (r2 * sqrt(r2));
            for (int k = 0; k < 3; k++) {
                dy[9 + 3*i + k] += m[j] * d[k] * inv;
                dy[9 + 3*j + k] -= m[i] * d[k] * inv;
            }
        }
}

static double energy(const double m[3], const double *y) {
    double e = 0;
    for (int i = 0; i < 3; i++) {
        double v2 = 0;
        for (int k = 0; k < 3; k++) v2 += y[9+3*i+k] * y[9+3*i+k];
        e += 0.5 * m[i] * v2;
        for (int j = i + 1; j < 3; j++) {
            double r2 = 0;
            for (int k = 0; k < 3; k++) { double d = y[3*j+k] - y[3*i+k]; r2 += d * d; }
            e -= m[i] * m[j] / sqrt(r2);
        }
    }
    return e;
}

/* One Dormand-Prince 5(4) step of size h. Returns the error estimate; yout gets the
 * fifth-order solution. k1 is supplied (first-same-as-last) and k7 is left in k[6]. */
static double dp5(const double m[3], const double *y, double h, double *yout, double k[7][N]) {
    static const double
        a21=1.0/5,
        a31=3.0/40, a32=9.0/40,
        a41=44.0/45, a42=-56.0/15, a43=32.0/9,
        a51=19372.0/6561, a52=-25360.0/2187, a53=64448.0/6561, a54=-212.0/729,
        a61=9017.0/3168, a62=-355.0/33, a63=46732.0/5247, a64=49.0/176, a65=-5103.0/18656,
        b1=35.0/384, b3=500.0/1113, b4=125.0/192, b5=-2187.0/6784, b6=11.0/84,
        e1=71.0/57600, e3=-71.0/16695, e4=71.0/1920, e5=-17253.0/339200, e6=22.0/525, e7=-1.0/40;
    double t[N];
    for (int i = 0; i < N; i++) t[i] = y[i] + h*a21*k[0][i];                       deriv(m, t, k[1]);
    for (int i = 0; i < N; i++) t[i] = y[i] + h*(a31*k[0][i]+a32*k[1][i]);         deriv(m, t, k[2]);
    for (int i = 0; i < N; i++) t[i] = y[i] + h*(a41*k[0][i]+a42*k[1][i]+a43*k[2][i]);
                                                                                   deriv(m, t, k[3]);
    for (int i = 0; i < N; i++) t[i] = y[i] + h*(a51*k[0][i]+a52*k[1][i]+a53*k[2][i]+a54*k[3][i]);
                                                                                   deriv(m, t, k[4]);
    for (int i = 0; i < N; i++) t[i] = y[i] + h*(a61*k[0][i]+a62*k[1][i]+a63*k[2][i]+a64*k[3][i]+a65*k[4][i]);
                                                                                   deriv(m, t, k[5]);
    for (int i = 0; i < N; i++)
        yout[i] = y[i] + h*(b1*k[0][i]+b3*k[2][i]+b4*k[3][i]+b5*k[4][i]+b6*k[5][i]);
    deriv(m, yout, k[6]);
    double err = 0;
    for (int i = 0; i < N; i++) {
        double d = h*(e1*k[0][i]+e3*k[2][i]+e4*k[3][i]+e5*k[4][i]+e6*k[5][i]+e7*k[6][i]);
        double sc = ATOL + RTOL * fmax(fabs(y[i]), fabs(yout[i]));
        double r = d / sc;
        err += r * r;
    }
    return sqrt(err / N);
}

/* One attempt's samples: three bodies, STEPS + 1 times, six coordinates. */
static double samples[3][STEPS + 1][6];

static void keep(int body, int step, const double *y) {
    double *d = samples[body][step];
    for (int k = 0; k < 3; k++) { d[k] = y[3*body + k]; d[3 + k] = y[9 + 3*body + k]; }
}

static void emit(uint32_t id) {
    for (int b = 0; b < 3; b++)
        for (int s = 0; s <= STEPS; s++) {
            unsigned char buf[4 + 1 + 2 + 6 * 8];
            uint16_t step = (uint16_t)s;
            memcpy(buf, &id, 4);
            buf[4] = (unsigned char)(b + 1);
            memcpy(buf + 5, &step, 2);
            memcpy(buf + 7, samples[b][s], 48);
            fwrite(buf, sizeof buf, 1, stdout);
        }
}

int main(int argc, char **argv) {
    FILE *sum = fopen(argv[1], "w");
    if (!sum) { perror("summary"); return 1; }
    if (argc > 2) RTOL = atof(argv[2]);
    char *line = NULL; size_t cap = 0;
    while (getline(&line, &cap, stdin) > 0) {
        double m[3], y[N], y0[N], period;
        uint32_t id;
        char *p = line;
        id = strtoul(p, &p, 10);
        for (int i = 0; i < 3; i++) m[i] = strtod(p, &p);
        for (int i = 0; i < N; i++) y[i] = strtod(p, &p);
        period = strtod(p, &p);
        memcpy(y0, y, sizeof y);

        double best_drift = -1, best_ret = 0, best_rtol = RTOL;
        long best_steps = 0;
        static double best[3][STEPS + 1][6];

        for (int attempt = 0; attempt < ATTEMPTS; attempt++) {
            double rtol = RTOL * pow(0.01, attempt);
            double save = RTOL;
            RTOL = rtol;
            memcpy(y, y0, sizeof y);

            double e0 = energy(m, y), h = period / 65536, worst = 0;
            long nsteps = 0;
            int ran_away = 0;
            double k[7][N], yn[N];
            deriv(m, y, k[0]);
            for (int b = 0; b < 3; b++) keep(b, 0, y);
            for (int s = 1; s <= STEPS; s++) {
                double target = period * s / (double)STEPS, t = period * (s - 1) / (double)STEPS;
                while (t < target) {
                    double hh = h > target - t ? target - t : h;
                    double err = dp5(m, y, hh, yn, k);
                    if (err <= 1.0 || hh <= period * 1e-14) {
                        t += hh;
                        memcpy(y, yn, sizeof y);
                        memcpy(k[0], k[6], sizeof k[0]);     /* first same as last */
                        nsteps++;
                        double drift = fabs((energy(m, y) - e0) / e0);
                        if (drift > worst) worst = drift;
                    }
                    /* The classic controller, with the usual clamps so one bad step cannot
                     * make the next one wild. hh, not h, is what the error refers to after a
                     * clamp. */
                    double f = 0.9 * pow(err > 1e-30 ? err : 1e-30, -0.2);
                    h = hh * fmin(5.0, fmax(0.2, f));
                    if (h < period * 1e-14) h = period * 1e-14;
                    if (nsteps > MAX_STEPS) { ran_away = 1; break; }
                }
                for (int b = 0; b < 3; b++) keep(b, s, y);
                if (ran_away) break;
            }
            RTOL = save;
            if (ran_away) { fprintf(stderr, "orbit %u gave up at rtol %g\n", id, rtol); break; }

            double ret = 0;
            for (int i = 0; i < N; i++) ret = fmax(ret, fabs(y[i] - y0[i]));
            if (best_drift < 0 || worst < best_drift) {
                best_drift = worst; best_ret = ret; best_steps = nsteps; best_rtol = rtol;
                memcpy(best, samples, sizeof best);
            }
            if (worst <= RETRY_ABOVE) break;
        }
        memcpy(samples, best, sizeof samples);
        emit(id);
        double worst = best_drift, ret = best_ret;
        long nsteps = best_steps;

        fprintf(sum, "%u\t%.17g\t%.17g\t%ld\t%.17g\n", id, worst, ret, nsteps, best_rtol);
    }
    fclose(sum);
    return 0;
}
