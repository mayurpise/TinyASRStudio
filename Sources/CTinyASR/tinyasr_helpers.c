#define _POSIX_C_SOURCE 200809L

#include "tinyasr_helpers.h"

#include <errno.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>
#include <zlib.h>

#ifdef __APPLE__
#include <dispatch/dispatch.h>
#include <sys/sysctl.h>
#endif

static void write_err(char *err, size_t err_len, const char *msg) {
    if (err == NULL || err_len == 0) {
        return;
    }
    if (msg == NULL) {
        err[0] = '\0';
        return;
    }
    size_t n = strlen(msg);
    if (n >= err_len) {
        n = err_len - 1;
    }
    memcpy(err, msg, n);
    err[n] = '\0';
}

uint32_t tinyasr_recommended_threads(void) {
#ifdef __APPLE__
    int perf_cores = 0;
    size_t size = sizeof(perf_cores);
    if (sysctlbyname("hw.perflevel0.physicalcpu", &perf_cores, &size, NULL, 0) == 0 && perf_cores > 0) {
        if (perf_cores > 6) {
            return 6;
        }
        return (uint32_t)perf_cores;
    }
    int phys_cores = 0;
    size = sizeof(phys_cores);
    if (sysctlbyname("hw.physicalcpu", &phys_cores, &size, NULL, 0) == 0 && phys_cores > 0) {
        if (phys_cores > 6) {
            return 6;
        }
        return (uint32_t)phys_cores;
    }
    long ncpu = sysconf(_SC_NPROCESSORS_ONLN);
    if (ncpu < 1) {
        return 1;
    }
    return ncpu > 6 ? 6U : (uint32_t)ncpu;
#else
    long ncpu = sysconf(_SC_NPROCESSORS_ONLN);
    if (ncpu < 1) {
        return 1;
    }
    return ncpu > 4 ? 4U : (uint32_t)ncpu;
#endif
}

double tinyasr_monotonic_seconds(void) {
    struct timespec ts;
#ifdef __APPLE__
    clock_gettime(CLOCK_UPTIME_RAW, &ts);
#else
    clock_gettime(CLOCK_MONOTONIC, &ts);
#endif
    return (double)ts.tv_sec + (double)ts.tv_nsec * 1e-9;
}

#ifdef __APPLE__
static void gcd_parallel_for_asr(void *user, size_t n, tinyasr_task task, void *ctx) {
    (void)user;
    if (n == 0 || task == NULL) {
        return;
    }
    dispatch_apply_f(n, DISPATCH_APPLY_AUTO, ctx, task);
}

static void gcd_parallel_for_lid(void *user, size_t n, tinylid_task task, void *ctx) {
    (void)user;
    if (n == 0 || task == NULL) {
        return;
    }
    dispatch_apply_f(n, DISPATCH_APPLY_AUTO, ctx, task);
}
#endif

void tinyasr_enable_platform_parallel(tinyasr_models *m, uint32_t threads) {
    if (m == NULL) {
        return;
    }
    uint32_t count = threads > 0 ? threads : tinyasr_recommended_threads();
    if (count < 1) {
        count = 1;
    }
#ifdef __APPLE__
    if (count > 1) {
        tinyasr_set_parallel_for(m, gcd_parallel_for_asr, NULL, count);
    } else {
        tinyasr_set_parallel_for(m, NULL, NULL, 1);
    }
#else
    tinyasr_set_threads(m, count);
#endif
}

void tinylid_enable_platform_parallel(TinylidModel *m, uint32_t threads) {
    if (m == NULL) {
        return;
    }
    uint32_t count = threads > 0 ? threads : tinyasr_recommended_threads();
    if (count < 1) {
        count = 1;
    }
#ifdef __APPLE__
    if (count > 1) {
        tinylid_set_parallel_for(m, gcd_parallel_for_lid, NULL, count);
    } else {
        tinylid_set_parallel_for(m, NULL, NULL, 1);
    }
#else
    tinylid_set_threads(m, count);
#endif
}

int tinyasr_gunzip_file(const char *src_path, const char *dst_path, char *err, size_t err_len) {
    if (src_path == NULL || dst_path == NULL || src_path[0] == '\0' || dst_path[0] == '\0') {
        write_err(err, err_len, "Invalid source or destination path.");
        return 0;
    }

    size_t dst_len = strlen(dst_path);
    size_t tmp_cap = dst_len + 5;
    char *tmp_path = (char *)malloc(tmp_cap);
    if (tmp_path == NULL) {
        write_err(err, err_len, "Out of memory allocating temporary path.");
        return 0;
    }
    snprintf(tmp_path, tmp_cap, "%s.tmp", dst_path);

    gzFile gz = gzopen(src_path, "rb");
    if (gz == NULL) {
        char msg[256];
        snprintf(msg, sizeof(msg), "Failed to open '%s': %s", src_path, strerror(errno));
        write_err(err, err_len, msg);
        free(tmp_path);
        return 0;
    }

    /* zlib copies input that has no gzip header through unchanged. */
    if (gzdirect(gz)) {
        write_err(err, err_len, "The downloaded file is not a gzip archive.");
        gzclose(gz);
        free(tmp_path);
        return 0;
    }

    FILE *out = fopen(tmp_path, "wb");
    if (out == NULL) {
        char msg[256];
        snprintf(msg, sizeof(msg), "Failed to create '%s': %s", tmp_path, strerror(errno));
        write_err(err, err_len, msg);
        gzclose(gz);
        free(tmp_path);
        return 0;
    }

    unsigned char buf[65536];
    int nread = 0;
    int ok = 1;
    while ((nread = gzread(gz, buf, sizeof(buf))) > 0) {
        if (fwrite(buf, 1, (size_t)nread, out) != (size_t)nread) {
            char msg[256];
            snprintf(msg, sizeof(msg), "Write error for '%s': %s", tmp_path, strerror(errno));
            write_err(err, err_len, msg);
            ok = 0;
            break;
        }
    }

    if (ok && nread < 0) {
        int zerr = Z_OK;
        const char *zmsg = gzerror(gz, &zerr);
        char msg[256];
        snprintf(msg, sizeof(msg), "Decompression error reading '%s': %s", src_path, zmsg ? zmsg : "unknown");
        write_err(err, err_len, msg);
        ok = 0;
    }

    if (gzclose(gz) != Z_OK && ok) {
        write_err(err, err_len, "Failed to close gzip input stream cleanly.");
        ok = 0;
    }

    if (ok) {
        if (fflush(out) != 0 || fsync(fileno(out)) != 0) {
            char msg[256];
            snprintf(msg, sizeof(msg), "Failed to flush '%s': %s", tmp_path, strerror(errno));
            write_err(err, err_len, msg);
            ok = 0;
        }
    }

    if (fclose(out) != 0 && ok) {
        char msg[256];
        snprintf(msg, sizeof(msg), "Failed to close '%s': %s", tmp_path, strerror(errno));
        write_err(err, err_len, msg);
        ok = 0;
    }

    if (!ok) {
        unlink(tmp_path);
        free(tmp_path);
        return 0;
    }

    if (rename(tmp_path, dst_path) != 0) {
        char msg[256];
        snprintf(msg, sizeof(msg), "Failed to rename '%s' to '%s': %s", tmp_path, dst_path, strerror(errno));
        write_err(err, err_len, msg);
        unlink(tmp_path);
        free(tmp_path);
        return 0;
    }

    free(tmp_path);
    return 1;
}
