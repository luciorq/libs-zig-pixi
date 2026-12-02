/* zig-libsodium smoke test: sodium_init, the library version against the
   header, known answers for SHA-256 ("abc") and BLAKE2b-256 (""), a
   secretbox and an Ed25519 sign round trip with random keys (randombytes:
   RtlGenRandom), a tampered box rejected. Offline; prints OK. */
#include <stdio.h>
#include <string.h>
#include <sodium.h>

static int hex_eq(const unsigned char *bin, size_t n, const char *want) {
    char hex[2 * 64 + 1];
    sodium_bin2hex(hex, sizeof hex, bin, n);
    if (strcmp(hex, want) != 0) {
        printf("FAIL: got %s, want %s\n", hex, want);
        return 0;
    }
    return 1;
}

int main(void) {
    if (sodium_init() < 0) {
        printf("FAIL: sodium_init\n");
        return 1;
    }
    printf("libsodium %s (header %s)\n", sodium_version_string(), SODIUM_VERSION_STRING);
    if (strcmp(sodium_version_string(), SODIUM_VERSION_STRING) != 0) {
        printf("FAIL: library and header versions differ\n");
        return 1;
    }
    int ok = 1;

    unsigned char h[crypto_hash_sha256_BYTES];
    crypto_hash_sha256(h, (const unsigned char *)"abc", 3);
    ok &= hex_eq(h, sizeof h, "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad");

    unsigned char g[32];
    crypto_generichash(g, sizeof g, NULL, 0, NULL, 0);
    ok &= hex_eq(g, sizeof g, "0e5751c026e543b2e8ab2eb06099daa1d1e5df47778f7787faab45cdf12fe3a8");

    /* secretbox round trip */
    const unsigned char msg[] = "zig-libsodium";
    unsigned char key[crypto_secretbox_KEYBYTES], nonce[crypto_secretbox_NONCEBYTES];
    unsigned char box[crypto_secretbox_MACBYTES + sizeof msg], back[sizeof msg];
    crypto_secretbox_keygen(key);
    randombytes_buf(nonce, sizeof nonce);
    crypto_secretbox_easy(box, msg, sizeof msg, nonce, key);
    if (crypto_secretbox_open_easy(back, box, sizeof box, nonce, key) != 0
        || memcmp(back, msg, sizeof msg) != 0) {
        printf("FAIL: secretbox round trip\n");
        ok = 0;
    }
    box[0] ^= 1;
    if (crypto_secretbox_open_easy(back, box, sizeof box, nonce, key) == 0) {
        printf("FAIL: tampered box accepted\n");
        ok = 0;
    }

    /* Ed25519 */
    unsigned char pk[crypto_sign_PUBLICKEYBYTES], sk[crypto_sign_SECRETKEYBYTES];
    unsigned char sig[crypto_sign_BYTES];
    crypto_sign_keypair(pk, sk);
    crypto_sign_detached(sig, NULL, msg, sizeof msg, sk);
    if (crypto_sign_verify_detached(sig, msg, sizeof msg, pk) != 0) {
        printf("FAIL: signature not verified\n");
        ok = 0;
    }
    printf("aes256gcm available: %d\n", crypto_aead_aes256gcm_is_available());

    if (!ok) return 1;
    printf("OK\n");
    return 0;
}
