#ifndef TINYASR_HELPERS_H
#define TINYASR_HELPERS_H

#include <stddef.h>
#include <stdint.h>

#include "tinyasr.h"
#include "tinylid.h"

#ifdef __cplusplus
extern "C" {
#endif

/**
 * Recommended worker thread count for the current host.
 * On Apple Silicon, queries hw.perflevel0.physicalcpu (clamped 1..6).
 * Elsewhere, uses online CPU count (clamped 1..4).
 */
uint32_t tinyasr_recommended_threads(void);

/**
 * Monotonic timestamp in seconds suitable for tinyasr_session_new's clock callback.
 */
double tinyasr_monotonic_seconds(void);

/**
 * Configures multi-threading on tinyasr_models using GCD dispatch_apply_f on Apple
 * platforms and built-in Rust worker threads on non-Apple platforms.
 * If threads == 0, automatically chooses tinyasr_recommended_threads().
 */
void tinyasr_enable_platform_parallel(tinyasr_models *m, uint32_t threads);

/**
 * Configures multi-threading on TinylidModel using GCD dispatch_apply_f on Apple
 * platforms and built-in Rust worker threads on non-Apple platforms.
 * If threads == 0, automatically chooses tinyasr_recommended_threads().
 */
void tinylid_enable_platform_parallel(TinylidModel *m, uint32_t threads);

/**
 * Streams a gzip-compressed file from src_path to dst_path using zlib and an
 * atomic temporary file rename. Input that is not gzip is an error: a server can
 * answer a model download with a web page and status 200.
 * Returns 1 on success, or 0 on failure with a NUL-terminated reason in err.
 */
int tinyasr_gunzip_file(const char *src_path, const char *dst_path, char *err, size_t err_len);

#ifdef __cplusplus
}
#endif

#endif
