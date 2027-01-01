/* zig-ffmpeg smoke test: the six libraries CRAN's av links (libavfilter,
   libavformat, libavcodec, libswscale, libswresample, libavutil).
   - the build is LGPL (avutil_license, no --enable-gpl in the configuration)
     and has the external encoders zig-ffmpeg promises (libmp3lame,
     libvorbis, libaom-av1, libwebp) and the native codecs, muxers,
     demuxers and filters av's defaults use;
   - video: ten RGB24 96x72 frames, scaled to YUV420P 64x48 by libswscale,
     passed through a libavfilter graph (buffer, negate, buffersink),
     encoded with mpeg4 and muxed into ffmpeg-smoke.mp4 (file protocol);
     the file is opened again, probed and decoded back to ten 64x48 frames;
   - audio: one second of S16 stereo at 44.1 kHz, converted to FLTP by
     libswresample, encoded with libmp3lame and decoded back with mp3float
     (about as many samples), and encoded with libvorbis;
   - one frame each through libaom-av1 (realtime, fastest) and libwebp.
   Prints OK. */
#include <stdio.h>
#include <string.h>
#include <libavcodec/avcodec.h>
#include <libavfilter/avfilter.h>
#include <libavfilter/buffersink.h>
#include <libavfilter/buffersrc.h>
#include <libavformat/avformat.h>
#include <libavutil/avutil.h>
#include <libavutil/channel_layout.h>
#include <libavutil/imgutils.h>
#include <libavutil/opt.h>
#include <libswresample/swresample.h>
#include <libswscale/swscale.h>

#define W 64
#define H 48
#define NFRAMES 10
#define RATE 44100
#define OUT "ffmpeg-smoke.mp4"

static int fail(const char *what, int err) {
    char buf[AV_ERROR_MAX_STRING_SIZE] = "";
    if (err < 0) av_strerror(err, buf, sizeof buf);
    printf("FAIL: %s %s\n", what, buf);
    return 1;
}

static int check_components(void) {
    const char *enc[] = {"libmp3lame", "libvorbis", "libaom-av1", "libwebp", "libwebp_anim", "mpeg4", "png", "gif", "aac", "ac3", "flac", "mjpeg", "pcm_s16le", NULL};
    const char *dec[] = {"mp3float", "h264", "hevc", "vp8", "vp9", "libaom-av1", "png", "gif", "mjpeg", "aac", "vorbis", "opus", "flac", "webp", NULL};
    const char *mux[] = {"mp4", "mov", "matroska", "webm", "mp3", "ogg", "gif", "flv", "wav", "image2", NULL};
    const char *demux[] = {"mov", "matroska", "mp3", "ogg", "flv", "wav", "image2", "gif", NULL};
    const char *filt[] = {"buffer", "buffersink", "abuffer", "abuffersink", "scale", "format", "fps", "negate", "hue", "trim", "aresample", "aformat", NULL};
    for (int i = 0; enc[i]; i++)
        if (!avcodec_find_encoder_by_name(enc[i])) return fail(enc[i], 0);
    for (int i = 0; dec[i]; i++)
        if (!avcodec_find_decoder_by_name(dec[i])) return fail(dec[i], 0);
    for (int i = 0; mux[i]; i++)
        if (!av_guess_format(mux[i], NULL, NULL)) return fail(mux[i], 0);
    for (int i = 0; demux[i]; i++)
        if (!av_find_input_format(demux[i])) return fail(demux[i], 0);
    for (int i = 0; filt[i]; i++)
        if (!avfilter_get_by_name(filt[i])) return fail(filt[i], 0);
    return 0;
}

/* frames from a filter graph buffer -> negate -> buffersink */
static AVFilterGraph *graph;
static AVFilterContext *src, *sink;

static int make_graph(void) {
    char args[256];
    graph = avfilter_graph_alloc();
    snprintf(args, sizeof args, "video_size=%dx%d:pix_fmt=%d:time_base=1/10:pixel_aspect=1/1", W, H, AV_PIX_FMT_YUV420P);
    int r = avfilter_graph_create_filter(&src, avfilter_get_by_name("buffer"), "in", args, NULL, graph);
    if (r < 0) return fail("buffer", r);
    r = avfilter_graph_create_filter(&sink, avfilter_get_by_name("buffersink"), "out", NULL, NULL, graph);
    if (r < 0) return fail("buffersink", r);
    AVFilterInOut *outputs = avfilter_inout_alloc(), *inputs = avfilter_inout_alloc();
    outputs->name = av_strdup("in");
    outputs->filter_ctx = src;
    inputs->name = av_strdup("out");
    inputs->filter_ctx = sink;
    r = avfilter_graph_parse_ptr(graph, "negate,format=yuv420p", &inputs, &outputs, NULL);
    avfilter_inout_free(&inputs);
    avfilter_inout_free(&outputs);
    if (r < 0) return fail("avfilter_graph_parse_ptr", r);
    r = avfilter_graph_config(graph, NULL);
    if (r < 0) return fail("avfilter_graph_config", r);
    return 0;
}

static int write_video(void) {
    const AVCodec *codec = avcodec_find_encoder(AV_CODEC_ID_MPEG4);
    AVFormatContext *oc = NULL;
    int r = avformat_alloc_output_context2(&oc, NULL, NULL, OUT);
    if (r < 0) return fail("avformat_alloc_output_context2", r);
    AVStream *st = avformat_new_stream(oc, NULL);
    AVCodecContext *c = avcodec_alloc_context3(codec);
    c->width = W;
    c->height = H;
    c->pix_fmt = AV_PIX_FMT_YUV420P;
    c->time_base = (AVRational){1, 10};
    c->framerate = (AVRational){10, 1};
    c->gop_size = 5;
    if (oc->oformat->flags & AVFMT_GLOBALHEADER) c->flags |= AV_CODEC_FLAG_GLOBAL_HEADER;
    if ((r = avcodec_open2(c, codec, NULL)) < 0) return fail("avcodec_open2 mpeg4", r);
    avcodec_parameters_from_context(st->codecpar, c);
    st->time_base = c->time_base;
    if ((r = avio_open(&oc->pb, OUT, AVIO_FLAG_WRITE)) < 0) return fail("avio_open", r);
    if ((r = avformat_write_header(oc, NULL)) < 0) return fail("avformat_write_header", r);

    struct SwsContext *sws = sws_getContext(96, 72, AV_PIX_FMT_RGB24, W, H, AV_PIX_FMT_YUV420P, SWS_BILINEAR, NULL, NULL, NULL);
    if (!sws) return fail("sws_getContext", 0);
    if (make_graph()) return 1;
    AVFrame *rgb = av_frame_alloc(), *yuv = av_frame_alloc(), *filt = av_frame_alloc();
    rgb->format = AV_PIX_FMT_RGB24;
    rgb->width = 96;
    rgb->height = 72;
    yuv->format = AV_PIX_FMT_YUV420P;
    yuv->width = W;
    yuv->height = H;
    if (av_frame_get_buffer(rgb, 0) < 0 || av_frame_get_buffer(yuv, 0) < 0) return fail("av_frame_get_buffer", 0);
    AVPacket *pkt = av_packet_alloc();
    int packets = 0;
    for (int f = 0; f <= NFRAMES; f++) {
        if (f < NFRAMES) {
            av_frame_make_writable(rgb);
            av_frame_make_writable(yuv);
            for (int y = 0; y < 72; y++)
                for (int x = 0; x < 96; x++) {
                    uint8_t *p = rgb->data[0] + y * rgb->linesize[0] + 3 * x;
                    p[0] = (uint8_t)(x * 2 + f * 9);
                    p[1] = (uint8_t)(y * 3);
                    p[2] = (uint8_t)(x + y + f);
                }
            sws_scale(sws, (const uint8_t *const *)rgb->data, rgb->linesize, 0, 72, yuv->data, yuv->linesize);
            yuv->pts = f;
            if ((r = av_buffersrc_add_frame_flags(src, yuv, AV_BUFFERSRC_FLAG_KEEP_REF)) < 0) return fail("av_buffersrc_add_frame", r);
        } else if ((r = av_buffersrc_add_frame(src, NULL)) < 0) {
            return fail("av_buffersrc_add_frame (eof)", r);
        }
        while ((r = av_buffersink_get_frame(sink, filt)) >= 0) {
            if ((r = avcodec_send_frame(c, filt)) < 0) return fail("avcodec_send_frame", r);
            av_frame_unref(filt);
            while (avcodec_receive_packet(c, pkt) == 0) {
                if (!pkt->duration) pkt->duration = 1; /* else the last sample is outside the MP4 edit list */
                av_packet_rescale_ts(pkt, c->time_base, st->time_base);
                pkt->stream_index = st->index;
                if ((r = av_interleaved_write_frame(oc, pkt)) < 0) return fail("av_interleaved_write_frame", r);
                packets++;
            }
        }
    }
    avcodec_send_frame(c, NULL);
    while (avcodec_receive_packet(c, pkt) == 0) {
        if (!pkt->duration) pkt->duration = 1;
        av_packet_rescale_ts(pkt, c->time_base, st->time_base);
        pkt->stream_index = st->index;
        if ((r = av_interleaved_write_frame(oc, pkt)) < 0) return fail("av_interleaved_write_frame", r);
        packets++;
    }
    if ((r = av_write_trailer(oc)) < 0) return fail("av_write_trailer", r);
    avio_closep(&oc->pb);
    avformat_free_context(oc);
    avcodec_free_context(&c);
    sws_freeContext(sws);
    avfilter_graph_free(&graph);
    av_frame_free(&rgb);
    av_frame_free(&yuv);
    av_frame_free(&filt);
    av_packet_free(&pkt);
    if (packets != NFRAMES) {
        printf("FAIL: %d mpeg4 packets for %d frames\n", packets, NFRAMES);
        return 1;
    }
    return 0;
}

static int read_video(void) {
    AVFormatContext *ic = NULL;
    int r = avformat_open_input(&ic, OUT, NULL, NULL);
    if (r < 0) return fail("avformat_open_input", r);
    if ((r = avformat_find_stream_info(ic, NULL)) < 0) return fail("avformat_find_stream_info", r);
    const AVCodec *codec = NULL;
    int si = av_find_best_stream(ic, AVMEDIA_TYPE_VIDEO, -1, -1, &codec, 0);
    if (si < 0) return fail("av_find_best_stream", si);
    AVCodecParameters *par = ic->streams[si]->codecpar;
    if (par->codec_id != AV_CODEC_ID_MPEG4 || par->width != W || par->height != H) {
        printf("FAIL: stream is %s %dx%d\n", avcodec_get_name(par->codec_id), par->width, par->height);
        return 1;
    }
    AVCodecContext *c = avcodec_alloc_context3(codec);
    avcodec_parameters_to_context(c, par);
    if ((r = avcodec_open2(c, codec, NULL)) < 0) return fail("avcodec_open2 decoder", r);
    AVPacket *pkt = av_packet_alloc();
    AVFrame *fr = av_frame_alloc();
    int frames = 0;
    while (av_read_frame(ic, pkt) >= 0) {
        if (pkt->stream_index == si && avcodec_send_packet(c, pkt) >= 0)
            while (avcodec_receive_frame(c, fr) == 0) frames++;
        av_packet_unref(pkt);
    }
    avcodec_send_packet(c, NULL);
    while (avcodec_receive_frame(c, fr) == 0) frames++;
    printf("%s: %s %dx%d, %d frames\n", OUT, avcodec_get_name(par->codec_id), par->width, par->height, frames);
    av_frame_free(&fr);
    av_packet_free(&pkt);
    avcodec_free_context(&c);
    avformat_close_input(&ic);
    remove(OUT);
    if (frames != NFRAMES) {
        printf("FAIL: %d frames decoded\n", frames);
        return 1;
    }
    return 0;
}

/* encodes `in` (FLTP stereo at RATE) with the named encoder; with `dec`
   set, decodes the packets back and returns the samples in *decoded */
static int audio_round_trip(const char *name, const char *dec, AVFrame *in, long *decoded) {
    const AVCodec *codec = avcodec_find_encoder_by_name(name);
    AVCodecContext *c = avcodec_alloc_context3(codec);
    c->sample_fmt = AV_SAMPLE_FMT_FLTP;
    c->sample_rate = RATE;
    c->bit_rate = 128000;
    av_channel_layout_default(&c->ch_layout, 2);
    int r = avcodec_open2(c, codec, NULL);
    if (r < 0) return fail(name, r);
    AVCodecContext *d = NULL;
    if (dec) {
        const AVCodec *dc = avcodec_find_decoder_by_name(dec);
        d = avcodec_alloc_context3(dc);
        if ((r = avcodec_open2(d, dc, NULL)) < 0) return fail(dec, r);
    }
    AVFrame *fr = av_frame_alloc(), *out = av_frame_alloc();
    AVPacket *pkt = av_packet_alloc();
    int fs = c->frame_size > 0 ? c->frame_size : 1024, packets = 0, flushed = 0;
    long pos = 0;
    *decoded = 0;
    for (;;) {
        AVFrame *send = NULL;
        if (pos < in->nb_samples) {
            int n = in->nb_samples - pos < fs ? (int)(in->nb_samples - pos) : fs;
            fr->format = AV_SAMPLE_FMT_FLTP;
            fr->sample_rate = RATE;
            fr->nb_samples = n;
            av_channel_layout_copy(&fr->ch_layout, &c->ch_layout);
            if (av_frame_get_buffer(fr, 0) < 0) return fail("av_frame_get_buffer (audio)", 0);
            for (int ch = 0; ch < 2; ch++) memcpy(fr->data[ch], (float *)in->data[ch] + pos, (size_t)n * sizeof(float));
            fr->pts = pos;
            pos += n;
            send = fr;
        } else {
            flushed = 1; /* NULL once: drain the encoder */
        }
        if ((r = avcodec_send_frame(c, send)) < 0) return fail("avcodec_send_frame (audio)", r);
        av_frame_unref(fr);
        while ((r = avcodec_receive_packet(c, pkt)) == 0) {
            packets++;
            if (d && avcodec_send_packet(d, pkt) >= 0)
                while (avcodec_receive_frame(d, out) == 0) *decoded += out->nb_samples;
            av_packet_unref(pkt);
        }
        if (r == AVERROR_EOF) break;
        if (r != AVERROR(EAGAIN)) return fail("avcodec_receive_packet (audio)", r);
        if (flushed) return fail("encoder not drained", 0);
    }
    if (d && avcodec_send_packet(d, NULL) >= 0)
        while (avcodec_receive_frame(d, out) == 0) *decoded += out->nb_samples;
    printf("%s: %d packets\n", name, packets);
    av_frame_free(&fr);
    av_frame_free(&out);
    av_packet_free(&pkt);
    avcodec_free_context(&c);
    avcodec_free_context(&d);
    if (packets < 10) {
        printf("FAIL: %s wrote %d packets\n", name, packets);
        return 1;
    }
    return 0;
}

static int audio(void) {
    AVChannelLayout stereo;
    av_channel_layout_default(&stereo, 2);
    SwrContext *swr = NULL;
    int r = swr_alloc_set_opts2(&swr, &stereo, AV_SAMPLE_FMT_FLTP, RATE, &stereo, AV_SAMPLE_FMT_S16, RATE, 0, NULL);
    if (r < 0 || (r = swr_init(swr)) < 0) return fail("swr_init", r);
    static int16_t s16[2 * RATE];
    for (int i = 0; i < RATE; i++) {
        int t = i % 100;
        int s = t < 50 ? t * 400 - 10000 : 30000 - t * 400;
        s16[2 * i] = (int16_t)s;
        s16[2 * i + 1] = (int16_t)(s / 2);
    }
    AVFrame *fl = av_frame_alloc();
    fl->format = AV_SAMPLE_FMT_FLTP;
    fl->sample_rate = RATE;
    fl->nb_samples = RATE;
    av_channel_layout_copy(&fl->ch_layout, &stereo);
    if (av_frame_get_buffer(fl, 0) < 0) return fail("av_frame_get_buffer (fltp)", 0);
    const uint8_t *inp[1] = {(const uint8_t *)s16};
    int got = swr_convert(swr, fl->data, RATE, inp, RATE);
    int more = swr_convert(swr, fl->data, 0, NULL, 0);
    if (got != RATE || more < 0) {
        printf("FAIL: swr_convert gave %d samples\n", got);
        return 1;
    }
    swr_free(&swr);
    long decoded = 0;
    if (audio_round_trip("libmp3lame", "mp3float", fl, &decoded)) return 1;
    printf("mp3float: %ld samples decoded\n", decoded);
    if (decoded < RATE - 4096 || decoded > RATE + 4096) {
        printf("FAIL: %ld samples back from %d\n", decoded, RATE);
        return 1;
    }
    if (audio_round_trip("libvorbis", NULL, fl, &decoded)) return 1;
    av_frame_free(&fl);
    return 0;
}

/* one YUV420P frame through an encoder; returns the first packet's size */
static int one_frame(const char *name, const char *opts, int *bytes, uint8_t head[4]) {
    const AVCodec *codec = avcodec_find_encoder_by_name(name);
    AVCodecContext *c = avcodec_alloc_context3(codec);
    c->width = W;
    c->height = H;
    c->pix_fmt = AV_PIX_FMT_YUV420P;
    c->time_base = (AVRational){1, 10};
    c->thread_count = 1;
    AVDictionary *d = NULL;
    if (opts) av_dict_parse_string(&d, opts, "=", ":", 0);
    int r = avcodec_open2(c, codec, &d);
    av_dict_free(&d);
    if (r < 0) return fail(name, r);
    AVFrame *fr = av_frame_alloc();
    fr->format = AV_PIX_FMT_YUV420P;
    fr->width = W;
    fr->height = H;
    if (av_frame_get_buffer(fr, 0) < 0) return fail("av_frame_get_buffer (one)", 0);
    for (int p = 0; p < 3; p++)
        for (int y = 0; y < (p ? H / 2 : H); y++)
            for (int x = 0; x < (p ? W / 2 : W); x++) fr->data[p][y * fr->linesize[p] + x] = (uint8_t)(p ? 128 : x * 3 + y);
    fr->pts = 0;
    AVPacket *pkt = av_packet_alloc();
    *bytes = 0;
    if ((r = avcodec_send_frame(c, fr)) < 0) return fail("avcodec_send_frame (one)", r);
    avcodec_send_frame(c, NULL);
    while (avcodec_receive_packet(c, pkt) == 0) {
        if (!*bytes) {
            *bytes = pkt->size;
            memcpy(head, pkt->data, pkt->size < 4 ? (size_t)pkt->size : 4);
        }
        av_packet_unref(pkt);
    }
    av_frame_free(&fr);
    av_packet_free(&pkt);
    avcodec_free_context(&c);
    printf("%s: first packet %d bytes\n", name, *bytes);
    if (*bytes <= 0) {
        printf("FAIL: %s wrote no packet\n", name);
        return 1;
    }
    return 0;
}

int main(void) {
    printf("FFmpeg %s, libavcodec %s, %s\n", av_version_info(), AV_STRINGIFY(LIBAVCODEC_VERSION), avutil_license());
    if (!strstr(avutil_license(), "LGPL") || strstr(avcodec_configuration(), "--enable-gpl") || strstr(avcodec_configuration(), "--enable-nonfree")) {
        printf("FAIL: not an LGPL build: %s\n", avcodec_configuration());
        return 1;
    }
    if (check_components()) return 1;
    if (write_video() || read_video()) return 1;
    if (audio()) return 1;
    int bytes;
    uint8_t head[4] = {0};
    if (one_frame("libaom-av1", "usage=realtime:cpu-used=8", &bytes, head)) return 1;
    if (one_frame("libwebp", NULL, &bytes, head)) return 1;
    if (memcmp(head, "RIFF", 4) != 0) {
        puts("FAIL: libwebp packet is not RIFF");
        return 1;
    }
    puts("OK");
    return 0;
}
