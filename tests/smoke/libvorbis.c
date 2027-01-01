/* zig-libvorbis smoke test: encodes one second of a stereo triangle wave
   at 44.1 kHz with vorbisenc (VBR, quality 0.4), passes the three header
   packets and every audio packet to a decoder (vorbis_synthesis) and checks
   that about as many samples come back as went in; calls
   vorbisfile's ov_clear on an unused handle so libvorbisfile links too;
   prints OK. */
#include <stdio.h>
#include <string.h>
#include <vorbis/codec.h>
#include <vorbis/vorbisenc.h>
#include <vorbis/vorbisfile.h>

#define RATE 44100

static vorbis_info di;
static vorbis_comment dc;
static vorbis_dsp_state dd;
static vorbis_block db;
static int headers, decoding;
static long decoded;

static int decode(ogg_packet *op) {
    if (headers < 3) {
        if (vorbis_synthesis_headerin(&di, &dc, op)) return 1;
        if (++headers == 3) {
            if (vorbis_synthesis_init(&dd, &di) || vorbis_block_init(&dd, &db)) return 1;
            decoding = 1;
        }
        return 0;
    }
    if (vorbis_synthesis(&db, op) == 0) vorbis_synthesis_blockin(&dd, &db);
    float **pcm;
    int n;
    while ((n = vorbis_synthesis_pcmout(&dd, &pcm)) > 0) {
        decoded += n;
        vorbis_synthesis_read(&dd, n);
    }
    return 0;
}

int main(void) {
    printf("%s\n", vorbis_version_string());
    vorbis_info vi;
    vorbis_comment vc;
    vorbis_dsp_state vd;
    vorbis_block vb;
    vorbis_info_init(&vi);
    if (vorbis_encode_init_vbr(&vi, 2, RATE, 0.4f)) {
        puts("FAIL: vorbis_encode_init_vbr");
        return 1;
    }
    vorbis_comment_init(&vc);
    vorbis_comment_add_tag(&vc, "ENCODER", "zig-libvorbis smoke");
    vorbis_analysis_init(&vd, &vi);
    vorbis_block_init(&vd, &vb);
    vorbis_info_init(&di);
    vorbis_comment_init(&dc);

    ogg_packet h[3];
    vorbis_analysis_headerout(&vd, &vc, &h[0], &h[1], &h[2]);
    for (int i = 0; i < 3; i++)
        if (decode(&h[i])) {
            printf("FAIL: header %d\n", i);
            return 1;
        }

    long fed = 0;
    while (fed <= RATE) {
        if (fed < RATE) {
            float **buf = vorbis_analysis_buffer(&vd, 1024);
            int n = 0;
            for (; n < 1024 && fed + n < RATE; n++) {
                int t = (int)((fed + n) % 100);
                float s = (t < 50 ? t : 100 - t) / 50.0f - 0.5f;
                buf[0][n] = s;
                buf[1][n] = s * 0.5f;
            }
            vorbis_analysis_wrote(&vd, n);
            fed += n;
        } else {
            vorbis_analysis_wrote(&vd, 0); /* end of stream */
            fed++;
        }
        while (vorbis_analysis_blockout(&vd, &vb) == 1) {
            vorbis_analysis(&vb, NULL);
            vorbis_bitrate_addblock(&vb);
            ogg_packet op;
            while (vorbis_bitrate_flushpacket(&vd, &op))
                if (decode(&op)) {
                    puts("FAIL: decode");
                    return 1;
                }
        }
    }
    if (!decoding || decoded < RATE - 2048 || decoded > RATE + 2048) {
        printf("FAIL: %ld samples decoded from %d\n", decoded, RATE);
        return 1;
    }
    printf("%ld samples decoded\n", decoded);
    OggVorbis_File vf;
    memset(&vf, 0, sizeof vf);
    ov_clear(&vf);
    vorbis_block_clear(&vb);
    vorbis_dsp_clear(&vd);
    vorbis_comment_clear(&vc);
    vorbis_info_clear(&vi);
    puts("OK");
    return 0;
}
