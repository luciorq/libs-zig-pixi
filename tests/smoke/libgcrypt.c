/* zig-libgcrypt smoke test: gcry_check_version (initializes the library),
   SHA-256 of "abc" (ba7816bf...15ad, FIPS 180-2), HMAC-SHA256 (RFC 4231
   test case 2), AES-128-ECB (FIPS-197 C.1) through whichever
   implementation the build selected for the CPU (assembly or C), random
   bytes from the system source; prints OK. Offline. */
#include <stdio.h>
#include <string.h>
#include <gcrypt.h>

static void hex(const unsigned char *p, size_t n, char *out) {
    for (size_t i = 0; i < n; i++) sprintf(out + 2 * i, "%02x", p[i]);
}

int main(void) {
    int bad = 0;
    const char *v = gcry_check_version(GCRYPT_VERSION);
    if (!v) { printf("FAIL: gcry_check_version(%s)\n", GCRYPT_VERSION); return 1; }
    gcry_control(GCRYCTL_DISABLE_SECMEM, 0);
    gcry_control(GCRYCTL_INITIALIZATION_FINISHED, 0);
    printf("libgcrypt %s (header %s)\n", v, GCRYPT_VERSION);

    unsigned char d[32];
    char h[65];
    gcry_md_hash_buffer(GCRY_MD_SHA256, d, "abc", 3);
    hex(d, 32, h);
    printf("sha256(abc) = %s\n", h);
    if (strcmp(h, "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad") != 0) { printf("FAIL: sha256\n"); bad++; }

    gcry_md_hd_t md;
    if (gcry_md_open(&md, GCRY_MD_SHA256, GCRY_MD_FLAG_HMAC) || gcry_md_setkey(md, "Jefe", 4)) {
        printf("FAIL: hmac open\n"); bad++;
    } else {
        const char *msg = "what do ya want for nothing?";
        gcry_md_write(md, msg, strlen(msg));
        hex(gcry_md_read(md, 0), 32, h);
        if (strcmp(h, "5bdcc146bf60754e6a042426089575c75a003f089d2739839dec58b964ec3843") != 0) { printf("FAIL: hmac %s\n", h); bad++; }
        else printf("hmac-sha256: ok\n");
        gcry_md_close(md);
    }

    static const unsigned char key[16] = {0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15};
    static const unsigned char pt[16] = {0x00,0x11,0x22,0x33,0x44,0x55,0x66,0x77,0x88,0x99,0xaa,0xbb,0xcc,0xdd,0xee,0xff};
    unsigned char ct[16];
    gcry_cipher_hd_t c;
    if (gcry_cipher_open(&c, GCRY_CIPHER_AES128, GCRY_CIPHER_MODE_ECB, 0) || gcry_cipher_setkey(c, key, 16)
        || gcry_cipher_encrypt(c, ct, 16, pt, 16)) {
        printf("FAIL: aes\n"); bad++;
    } else {
        hex(ct, 16, h);
        if (strcmp(h, "69c4e0d86a7b0430d8cdb78070b4c55a") != 0) { printf("FAIL: aes %s\n", h); bad++; }
        else printf("aes-128: ok\n");
    }
    gcry_cipher_close(c);

    unsigned char r1[16], r2[16];
    gcry_randomize(r1, 16, GCRY_STRONG_RANDOM);
    gcry_randomize(r2, 16, GCRY_STRONG_RANDOM);
    if (memcmp(r1, r2, 16) == 0) { printf("FAIL: random\n"); bad++; }

    if (bad) return 1;
    printf("OK\n");
    return 0;
}
