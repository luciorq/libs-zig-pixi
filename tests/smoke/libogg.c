/* zig-libogg smoke test: writes three packets into an Ogg stream (one page
   each, ogg_stream_flush), feeds the pages to an ogg_sync_state, which
   checks each page's CRC, and reads the packets back with their sizes and
   bytes; prints OK. */
#include <stdio.h>
#include <string.h>
#include <ogg/ogg.h>

int main(void) {
    ogg_stream_state out, in;
    ogg_sync_state sync;
    if (ogg_stream_init(&out, 4242) || ogg_stream_init(&in, 4242) || ogg_sync_init(&sync)) {
        puts("FAIL: init");
        return 1;
    }
    static unsigned char data[3][700];
    long sizes[3] = {17, 300, 700};
    for (int p = 0; p < 3; p++) {
        for (long i = 0; i < sizes[p]; i++) data[p][i] = (unsigned char)(p * 31 + i);
        ogg_packet op = {data[p], sizes[p], p == 0, p == 2, p, p};
        if (ogg_stream_packetin(&out, &op)) {
            puts("FAIL: ogg_stream_packetin");
            return 1;
        }
        ogg_page og;
        while (ogg_stream_flush(&out, &og)) {
            char *buf = ogg_sync_buffer(&sync, og.header_len + og.body_len);
            memcpy(buf, og.header, (size_t)og.header_len);
            memcpy(buf + og.header_len, og.body, (size_t)og.body_len);
            ogg_sync_wrote(&sync, og.header_len + og.body_len);
        }
    }
    int got = 0;
    ogg_page pg;
    while (ogg_sync_pageout(&sync, &pg) == 1) {
        if (ogg_stream_pagein(&in, &pg)) {
            puts("FAIL: ogg_stream_pagein");
            return 1;
        }
        ogg_packet op;
        while (ogg_stream_packetout(&in, &op) == 1) {
            if (got > 2 || op.bytes != sizes[got] || memcmp(op.packet, data[got], (size_t)op.bytes)) {
                printf("FAIL: packet %d differs\n", got);
                return 1;
            }
            got++;
        }
    }
    if (got != 3) {
        printf("FAIL: %d packets read back\n", got);
        return 1;
    }
    ogg_stream_clear(&out);
    ogg_stream_clear(&in);
    ogg_sync_clear(&sync);
    puts("OK");
    return 0;
}
