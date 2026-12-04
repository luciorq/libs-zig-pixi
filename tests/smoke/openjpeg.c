/* zig-openjpeg smoke test: a synthetic 8-bit RGB image (odd size, three
   different planes) encoded losslessly (reversible 5/3 wavelet, RCT, one
   layer) to a raw J2K codestream and to a JP2 file, both in memory through
   opj_stream user read/write/skip/seek callbacks (no files), then decoded
   back and compared pixel for pixel. Encoder and decoder ask for 2 threads
   (opj_codec_set_threads); prints opj_version(), opj_has_thread_support()
   and opj_get_num_cpus(), then OK. opj_start_compress takes the image's
   component buffers (j2k.c sets comps[].data to NULL), so each round trip
   encodes a fresh image and the decoded pixels are compared with pixel().
   stdout is unbuffered and each step prints a line, so a crash shows
   where it happened. */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <openjpeg.h>

#define W 61
#define H 47
#define NC 3

/* a growable memory buffer with a position, the stream's user data */
typedef struct {
    unsigned char *data;
    size_t len, cap, pos;
} membuf;

static OPJ_SIZE_T mem_read(void *buf, OPJ_SIZE_T n, void *user) {
    membuf *m = user;
    if (m->pos >= m->len) return (OPJ_SIZE_T)-1;
    if (n > m->len - m->pos) n = m->len - m->pos;
    memcpy(buf, m->data + m->pos, n);
    m->pos += n;
    return n;
}

static OPJ_SIZE_T mem_write(void *buf, OPJ_SIZE_T n, void *user) {
    membuf *m = user;
    if (m->pos + n > m->cap) {
        size_t cap = m->cap ? m->cap : 4096;
        while (cap < m->pos + n) cap *= 2;
        unsigned char *p = realloc(m->data, cap);
        if (p == NULL) return (OPJ_SIZE_T)-1;
        m->data = p;
        m->cap = cap;
    }
    memcpy(m->data + m->pos, buf, n);
    m->pos += n;
    if (m->pos > m->len) m->len = m->pos;
    return n;
}

static OPJ_OFF_T mem_skip(OPJ_OFF_T n, void *user) {
    membuf *m = user;
    OPJ_OFF_T to = (OPJ_OFF_T)m->pos + n;
    if (to < 0) return -1;
    m->pos = (size_t)to;
    return n;
}

static OPJ_BOOL mem_seek(OPJ_OFF_T to, void *user) {
    membuf *m = user;
    if (to < 0) return OPJ_FALSE;
    m->pos = (size_t)to;
    return OPJ_TRUE;
}

static void on_error(const char *msg, void *user) {
    (void)user;
    fprintf(stderr, "openjpeg error: %s", msg);
}

static opj_stream_t *mem_stream(membuf *m, OPJ_BOOL input) {
    opj_stream_t *s = opj_stream_create(1024, input);
    if (s == NULL) return NULL;
    opj_stream_set_user_data(s, m, NULL);
    if (input) {
        opj_stream_set_read_function(s, mem_read);
        opj_stream_set_user_data_length(s, m->len);
    } else {
        opj_stream_set_write_function(s, mem_write);
    }
    opj_stream_set_skip_function(s, mem_skip);
    opj_stream_set_seek_function(s, mem_seek);
    return s;
}

static OPJ_INT32 pixel(int c, int x, int y) {
    switch (c) {
    case 0: return (x * 4 + y) & 0xff;
    case 1: return (y * 5 + 3 * x) & 0xff;
    default: return ((x * y) ^ 0x5a) & 0xff;
    }
}

static opj_image_t *make_image(void) {
    opj_image_cmptparm_t p[NC];
    memset(p, 0, sizeof p);
    for (int c = 0; c < NC; c++) {
        p[c].dx = p[c].dy = 1;
        p[c].w = W;
        p[c].h = H;
        p[c].prec = 8;
        p[c].sgnd = 0;
    }
    opj_image_t *img = opj_image_create(NC, p, OPJ_CLRSPC_SRGB);
    if (img == NULL) return NULL;
    img->x0 = img->y0 = 0;
    img->x1 = W;
    img->y1 = H;
    for (int c = 0; c < NC; c++)
        for (int y = 0; y < H; y++)
            for (int x = 0; x < W; x++) img->comps[c].data[y * W + x] = pixel(c, x, y);
    return img;
}

static int round_trip(const char *name, OPJ_CODEC_FORMAT fmt, const unsigned char *magic, size_t magic_len) {
    membuf m = {0};
    opj_image_t *img = make_image();
    if (img == NULL) { printf("FAIL: %s opj_image_create\n", name); return 1; }
    printf("%s: encode\n", name);
    opj_cparameters_t cp;
    opj_set_default_encoder_parameters(&cp);
    cp.tcp_numlayers = 1;
    cp.tcp_rates[0] = 0; /* lossless */
    cp.cp_disto_alloc = 1;
    cp.irreversible = 0; /* 5/3 reversible wavelet */
    cp.tcp_mct = 1;      /* RCT */
    cp.numresolution = 4;

    opj_codec_t *enc = opj_create_compress(fmt);
    if (enc == NULL) { printf("FAIL: %s opj_create_compress\n", name); return 1; }
    opj_set_error_handler(enc, on_error, NULL);
    if (!opj_setup_encoder(enc, &cp, img)) { printf("FAIL: %s opj_setup_encoder\n", name); return 1; }
    OPJ_BOOL et = opj_codec_set_threads(enc, 2);
    opj_stream_t *os = mem_stream(&m, OPJ_FALSE);
    if (os == NULL || !opj_start_compress(enc, img, os) || !opj_encode(enc, os) || !opj_end_compress(enc, os)) {
        printf("FAIL: %s encode\n", name);
        return 1;
    }
    opj_stream_destroy(os);
    opj_destroy_codec(enc);
    opj_image_destroy(img);
    if (m.len < magic_len || memcmp(m.data, magic, magic_len) != 0) {
        printf("FAIL: %s output does not start with the format's signature\n", name);
        return 1;
    }

    printf("%s: decode %zu bytes\n", name, m.len);
    m.pos = 0;
    opj_dparameters_t dp;
    opj_set_default_decoder_parameters(&dp);
    opj_codec_t *dec = opj_create_decompress(fmt);
    if (dec == NULL) { printf("FAIL: %s opj_create_decompress\n", name); return 1; }
    opj_set_error_handler(dec, on_error, NULL);
    if (!opj_setup_decoder(dec, &dp)) { printf("FAIL: %s opj_setup_decoder\n", name); return 1; }
    OPJ_BOOL dt = opj_codec_set_threads(dec, 2);
    if (dt != opj_has_thread_support()) {
        printf("FAIL: %s opj_codec_set_threads(decoder, 2) returned %d, thread support %d\n", name, dt,
               opj_has_thread_support());
        return 1;
    }
    opj_stream_t *is = mem_stream(&m, OPJ_TRUE);
    opj_image_t *out = NULL;
    if (is == NULL || !opj_read_header(is, dec, &out) || !opj_decode(dec, is, out) ||
        !opj_end_decompress(dec, is)) {
        printf("FAIL: %s decode\n", name);
        return 1;
    }
    opj_stream_destroy(is);
    opj_destroy_codec(dec);

    if (out->numcomps != NC || out->x1 - out->x0 != W || out->y1 - out->y0 != H) {
        printf("FAIL: %s decoded %u components %ux%u\n", name, out->numcomps, out->x1 - out->x0,
               out->y1 - out->y0);
        return 1;
    }
    for (int c = 0; c < NC; c++) {
        opj_image_comp_t *k = &out->comps[c];
        if (k->w != W || k->h != H || k->prec != 8 || k->sgnd) {
            printf("FAIL: %s component %d is %ux%u prec %u sgnd %u\n", name, c, k->w, k->h, k->prec, k->sgnd);
            return 1;
        }
        for (int y = 0; y < H; y++)
            for (int x = 0; x < W; x++)
                if (k->data[y * W + x] != pixel(c, x, y)) {
                    printf("FAIL: %s component %d pixel (%d,%d): %d, want %d\n", name, c, x, y,
                           k->data[y * W + x], pixel(c, x, y));
                    return 1;
                }
    }
    printf("%s: %zu bytes for %d raw, lossless round trip exact; threads encoder %d decoder %d\n", name, m.len,
           W * H * NC, et, dt);
    opj_image_destroy(out);
    free(m.data);
    return 0;
}

int main(void) {
    setvbuf(stdout, NULL, _IONBF, 0);
    printf("opj_version: %s\n", opj_version());
    printf("opj_has_thread_support: %d\n", opj_has_thread_support());
    printf("opj_get_num_cpus: %d\n", opj_get_num_cpus());
    if (strncmp(opj_version(), "2.5.", 4) != 0) {
        puts("FAIL: version");
        return 1;
    }
    static const unsigned char soc[] = {0xff, 0x4f, 0xff, 0x51};
    static const unsigned char jp2[] = {0x00, 0x00, 0x00, 0x0c, 'j', 'P', ' ', ' ', 0x0d, 0x0a, 0x87, 0x0a};
    if (round_trip("J2K", OPJ_CODEC_J2K, soc, sizeof soc) || round_trip("JP2", OPJ_CODEC_JP2, jp2, sizeof jp2))
        return 1;
    puts("OK");
    return 0;
}
