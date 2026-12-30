#include <assert.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "tinyasr.h"
#include "tinyasr_helpers.h"
#include "tinylid.h"

static uint8_t *read_entire_file(const char *path, size_t *out_len) {
    FILE *f = fopen(path, "rb");
    if (!f) {
        fprintf(stderr, "Failed to open file: %s\n", path);
        return NULL;
    }
    if (fseek(f, 0, SEEK_END) != 0) {
        fclose(f);
        return NULL;
    }
    long size = ftell(f);
    if (size <= 0) {
        fclose(f);
        return NULL;
    }
    if (fseek(f, 0, SEEK_SET) != 0) {
        fclose(f);
        return NULL;
    }
    uint8_t *buf = (uint8_t *)malloc((size_t)size);
    if (!buf) {
        fclose(f);
        return NULL;
    }
    size_t read_n = fread(buf, 1, (size_t)size, f);
    fclose(f);
    if (read_n != (size_t)size) {
        free(buf);
        return NULL;
    }
    *out_len = (size_t)size;
    return buf;
}

static void check_json_array(const char *label, const char *json) {
    assert(json != NULL);
    size_t len = strlen(json);
    if (len < 2 || json[0] != '[' || json[len - 1] != ']') {
        fprintf(stderr, "%s returned invalid JSON array: %s\n", label, json);
        abort();
    }
}

int main(int argc, char **argv) {
    if (argc < 2) {
        fprintf(stderr, "Usage: %s <models-dir>\n", argv[0]);
        return 2;
    }
    const char *dir = argv[1];
    char err[512];

    uint32_t ver = tinyasr_version();
    printf("[1] tinyasr_version() = %u\n", ver);
    assert(ver == 10);

    uint32_t rec_threads = tinyasr_recommended_threads();
    double t0 = tinyasr_monotonic_seconds();
    printf("[2] recommended_threads=%u, monotonic=%.6f\n", rec_threads, t0);
    assert(rec_threads >= 1);
    assert(t0 >= 0.0);

    char asr_gz[512], vad_gz[512], lid_gz[512], par_gz[512];
    char asr_raw[512], vad_raw[512], lid_raw[512], par_raw[512], not_gzip_out[512];
    snprintf(asr_gz, sizeof(asr_gz), "%s/en-ru-uk.tzf.gz", dir);
    snprintf(vad_gz, sizeof(vad_gz), "%s/silero_vad.onnx.gz", dir);
    snprintf(lid_gz, sizeof(lid_gz), "%s/tinylid.bin.gz", dir);
    snprintf(par_gz, sizeof(par_gz), "%s/tinypar.tpar.gz", dir);

    snprintf(asr_raw, sizeof(asr_raw), "%s/en-ru-uk.tzf", dir);
    snprintf(vad_raw, sizeof(vad_raw), "%s/silero_vad.onnx", dir);
    snprintf(lid_raw, sizeof(lid_raw), "%s/tinylid.bin", dir);
    snprintf(par_raw, sizeof(par_raw), "%s/tinypar.tpar", dir);
    snprintf(not_gzip_out, sizeof(not_gzip_out), "%s/not_gzip.out", dir);

    printf("[3] Decompressing model assets with tinyasr_gunzip_file...\n");
    err[0] = '\0';
    if (!tinyasr_gunzip_file(asr_gz, asr_raw, err, sizeof(err))) {
        fprintf(stderr, "gunzip asr failed: %s\n", err);
        return 1;
    }
    if (!tinyasr_gunzip_file(vad_gz, vad_raw, err, sizeof(err))) {
        fprintf(stderr, "gunzip vad failed: %s\n", err);
        return 1;
    }
    if (!tinyasr_gunzip_file(lid_gz, lid_raw, err, sizeof(err))) {
        fprintf(stderr, "gunzip lid failed: %s\n", err);
        return 1;
    }
    if (!tinyasr_gunzip_file(par_gz, par_raw, err, sizeof(err))) {
        fprintf(stderr, "gunzip par failed: %s\n", err);
        return 1;
    }
    /* A file that is not gzip must be rejected and must not reach the destination. */
    if (tinyasr_gunzip_file(vad_raw, not_gzip_out, err, sizeof(err)) || fopen(not_gzip_out, "rb") != NULL) {
        fprintf(stderr, "gunzip installed a file that is not gzip\n");
        return 1;
    }

    printf("[4] Loading en-ru-uk.tzf + silero_vad.onnx via tinyasr_load_file...\n");
    err[0] = '\0';
    tinyasr_models *models = tinyasr_load_file(asr_raw, vad_raw, err, sizeof(err));
    if (!models) {
        fprintf(stderr, "tinyasr_load_file failed: %s\n", err);
        return 1;
    }

    uint32_t chunk_ms = tinyasr_chunk_ms(models);
    uint32_t lang_count = tinyasr_lang_count(models);
    printf("    chunk_ms=%u, lang_count=%u\n", chunk_ms, lang_count);
    assert(chunk_ms > 0);
    assert(lang_count == 3);
    assert(strcmp(tinyasr_lang(models, 0), "en") == 0);
    assert(strcmp(tinyasr_lang(models, 1), "ru") == 0);
    assert(strcmp(tinyasr_lang(models, 2), "uk") == 0);

    printf("[5] Binding tinypar.tpar via tinyasr_set_para_file...\n");
    err[0] = '\0';
    if (!tinyasr_set_para_file(models, par_raw, err, sizeof(err))) {
        fprintf(stderr, "tinyasr_set_para_file failed: %s\n", err);
        tinyasr_free(models);
        return 1;
    }

    tinyasr_enable_platform_parallel(models, 0);

    printf("[6] Verifying v10 single-language rejection for \"en,ru\"...\n");
    err[0] = '\0';
    tinyasr_session *bad = tinyasr_session_new(models, "en,ru", tinyasr_monotonic_seconds, 4, 0, err, sizeof(err));
    assert(bad == NULL);
    assert(strlen(err) > 0);
    printf("    Rejected as expected: %s\n", err);

    /* Generate 2.0 seconds of audio: 1.0 s silence + 1.0 s 440 Hz sine tone. */
    const size_t total_samples = 32000;
    float *pcm = (float *)calloc(total_samples, sizeof(float));
    assert(pcm != NULL);
    for (size_t i = 16000; i < total_samples; i++) {
        double t = (double)(i - 16000) / 16000.0;
        pcm[i] = (float)(0.25 * sin(2.0 * 3.14159265358979323846 * 440.0 * t));
    }

    printf("[7] Running live session push/finish...\n");
    err[0] = '\0';
    tinyasr_session *session = tinyasr_session_new(models, "en", tinyasr_monotonic_seconds, 4, 0, err, sizeof(err));
    if (!session) {
        fprintf(stderr, "tinyasr_session_new failed: %s\n", err);
        free(pcm);
        tinyasr_free(models);
        return 1;
    }
    assert(strcmp(tinyasr_session_lang(session), "en") == 0);
    tinyasr_session_set_context(session, "TinyASR Studio", "Test description", "Dictation", 1.5f);

    const char *ev_push = tinyasr_session_push(session, pcm, total_samples);
    check_json_array("tinyasr_session_push", ev_push);
    /* The next call on the session invalidates this string. */
    printf("    session_push=%s\n", ev_push);
    const char *ev_fin = tinyasr_session_finish(session);
    check_json_array("tinyasr_session_finish", ev_fin);
    printf("    session_finish=%s\n", ev_fin);
    tinyasr_session_free(session);

    printf("[8] Running file transcription push/finish/drain...\n");
    err[0] = '\0';
    tinyasr_file *file_job = tinyasr_file_new(models, "en", 4, err, sizeof(err));
    if (!file_job) {
        fprintf(stderr, "tinyasr_file_new failed: %s\n", err);
        free(pcm);
        tinyasr_free(models);
        return 1;
    }
    assert(strcmp(tinyasr_file_lang(file_job), "en") == 0);
    tinyasr_file_set_context(file_job, "Sample Recording", "Unit test", "", 0.0f);
    tinyasr_file_push(file_job, pcm, total_samples);
    tinyasr_file_finish(file_job);
    const char *piece = NULL;
    while ((piece = tinyasr_file_next(file_job)) != NULL) {
        check_json_array("tinyasr_file_next", piece);
    }
    float prog = tinyasr_file_progress(file_job);
    float pos = tinyasr_file_position(file_job);
    printf("    file_progress=%.3f, file_position=%.3f\n", prog, pos);
    assert(prog >= 0.0f && prog <= 1.0f);
    assert(pos >= 0.0f);
    tinyasr_file_free(file_job);

    printf("[9] Testing TinyLID load, set_vad, detect, and predict_parallel...\n");
    size_t lid_len = 0, vad_len = 0;
    uint8_t *lid_bytes = read_entire_file(lid_raw, &lid_len);
    uint8_t *vad_bytes = read_entire_file(vad_raw, &vad_len);
    assert(lid_bytes != NULL && vad_bytes != NULL);

    TinylidModel *lid = tinylid_load(lid_bytes, lid_len);
    assert(lid != NULL);
    int32_t vad_rc = tinylid_set_vad(lid, vad_bytes, vad_len);
    assert(vad_rc == 0);
    free(lid_bytes);
    free(vad_bytes);

    tinylid_enable_platform_parallel(lid, 0);
    uint32_t n_lid = tinylid_num_languages(lid);
    printf("    tinylid_num_languages=%u\n", n_lid);
    assert(n_lid > 50);

    char detected[32] = {0};
    float det_p = 0.0f;
    int32_t det_rc = tinylid_detect(lid, pcm, total_samples, "en,ru,uk", detected, sizeof(detected), &det_p);
    assert(det_rc == 0 || det_rc == 1);
    printf("    tinylid_detect rc=%d lang=\"%s\" p=%.3f\n", det_rc, detected, det_p);

    float *probs = (float *)calloc(n_lid, sizeof(float));
    assert(probs != NULL);
    int32_t pred_rc = tinylid_predict_parallel(lid, pcm, total_samples, 16000, 0, probs);
    assert(pred_rc == 0);
    float sum = 0.0f;
    for (uint32_t i = 0; i < n_lid; i++) {
        sum += probs[i];
    }
    printf("    tinylid_predict_parallel prob sum=%.4f\n", sum);
    assert(sum > 0.99f && sum < 1.01f);

    free(probs);
    tinylid_free(lid);
    free(pcm);
    tinyasr_free(models);

    printf("ALL C INTEGRATION CHECKS PASSED!\n");
    return 0;
}
