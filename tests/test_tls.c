#define _POSIX_C_SOURCE 200809L
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include <stdbool.h>
#include <unistd.h>
#include <signal.h>
#include <time.h>
#include <fcntl.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <sys/wait.h>
#include "../include/if_tls.h"

static int checks = 0;
static int failures = 0;
static void check(bool cond, const char *name) {
    checks++;
    if (!cond) {
        failures++;
        printf("FAIL %s\n", name);
    }
}
static int hexval(char ch) {
    if (ch >= '0' && ch <= '9') return ch - '0';
    if (ch >= 'a' && ch <= 'f') return ch - 'a' + 10;
    if (ch >= 'A' && ch <= 'F') return ch - 'A' + 10;
    return -1;
}
static size_t unhex(const char *hex, uint8_t *out) {
    size_t n = strlen(hex) / 2;
    for (size_t i = 0; i < n; i++) out[i] = (uint8_t)((hexval(hex[i * 2]) << 4) | hexval(hex[i * 2 + 1]));
    return n;
}
static void check_hex(const uint8_t *got, const char *expected_hex, const char *name) {
    uint8_t expected[1024];
    size_t n = unhex(expected_hex, expected);
    check(memcmp(got, expected, n) == 0, name);
}
static void fill_pattern(uint8_t *buf, size_t len, unsigned seed) {
    uint32_t x = seed;
    for (size_t i = 0; i < len; i++) {
        x = x * 1664525u + 1013904223u;
        buf[i] = (uint8_t)(x >> 24);
    }
}

static void test_hashes(void) {
    uint8_t out[64];
    if_sha256((const uint8_t *)"abc", 3, out);
    check_hex(out, "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad", "sha256 abc");
    if_sha256((const uint8_t *)"", 0, out);
    check_hex(out, "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855", "sha256 empty");
    const char *msg56 = "abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq";
    if_sha256((const uint8_t *)msg56, strlen(msg56), out);
    check_hex(out, "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1", "sha256 56");
    if_sha384((const uint8_t *)"abc", 3, out);
    check_hex(out, "cb00753f45a35e8bb5a03d699ac65007272c32ab0eded1631a8b605a43ff5bed8086072ba1e7cc2358baeca134c825a7", "sha384 abc");
    if_sha384((const uint8_t *)"", 0, out);
    check_hex(out, "38b060a751ac96384cd9327eb1b1e36a21fdb71114be07434c0cc7bf63f6e1da274edebfe76f65fbd51ad2f14898b95b", "sha384 empty");
    if_sha512((const uint8_t *)"abc", 3, out);
    check_hex(out, "ddaf35a193617abacc417349ae20413112e6fa4e89a97ea20a9eeee64b55d39a2192992a274fc1a836ba3c23a3feebbd454d4423643ce80e2a9ac94fa54ca49f", "sha512 abc");
    if_sha512((const uint8_t *)"", 0, out);
    check_hex(out, "cf83e1357eefb8bdf1542850d66d8007d620e4050b5715dc83f4a921d36ce9ce47d0d13c5d85f2b0ff8318d2877eec2f63b931bd47417a81a538327af927da3e", "sha512 empty");
    if_sha512((const uint8_t *)msg56, strlen(msg56), out);
    check_hex(out, "204a8fc6dda82f0a0ced7beb8e08a41657c16ef468b228a8279be331a703c33596fd15c13b1b07f9aa1d3bea57789ca031ad85c7a71dd70354ec631238ca3445", "sha512 56");
    uint8_t *million = malloc(1000000);
    check(million != NULL, "malloc million");
    if (million) {
        memset(million, 'a', 1000000);
        if_sha256(million, 1000000, out);
        check_hex(out, "cdc76e5c9914fb9281a1c7e284d73e67f1809a48a497200e046d39ccc7112cd0", "sha256 million a");
        free(million);
    }
    check(if_hash(99, (const uint8_t *)"x", 1, out) != 0, "hash bad alg rejected");
    check(if_sha256(NULL, 3, out) != 0, "hash null rejected");
}

static void test_hmac_hkdf(void) {
    uint8_t out[128];
    uint8_t key[131];
    memset(key, 0x0b, 20);
    if_hmac(IF_HASH_SHA256, key, 20, (const uint8_t *)"Hi There", 8, out);
    check_hex(out, "b0344c61d8db38535ca8afceaf0bf12b881dc200c9833da726e9376c2e32cff7", "hmac sha256 case1");
    if_hmac(IF_HASH_SHA256, (const uint8_t *)"Jefe", 4, (const uint8_t *)"what do ya want for nothing?", 28, out);
    check_hex(out, "5bdcc146bf60754e6a042426089575c75a003f089d2739839dec58b964ec3843", "hmac sha256 case2");
    memset(key, 0xaa, 131);
    const char *longmsg = "Test Using Larger Than Block-Size Key - Hash Key First";
    if_hmac(IF_HASH_SHA256, key, 131, (const uint8_t *)longmsg, strlen(longmsg), out);
    check_hex(out, "60e431591ee0b67f0d8a26aacbf5b77f8e0bc6213728c5140546040f0ee37f54", "hmac sha256 case6");
    memset(key, 0x0b, 20);
    if_hmac(IF_HASH_SHA384, key, 20, (const uint8_t *)"Hi There", 8, out);
    check_hex(out, "afd03944d84895626b0825f4ab46907f15f9dadbe4101ec682aa034c7cebc59cfaea9ea9076ede7f4af152e8b2fa9cb6", "hmac sha384 case1");
    if_hmac(IF_HASH_SHA512, key, 20, (const uint8_t *)"Hi There", 8, out);
    check_hex(out, "87aa7cdea5ef619d4ff0b4241a1d6cb02379f4e2ce4ec2787ad0b30545e17cdedaa833b7d6b8a702038b274eaea3f4e4be9d914eeb61f1702e696c203a126854", "hmac sha512 case1");
    uint8_t ikm[22];
    memset(ikm, 0x0b, 22);
    uint8_t salt[13];
    for (int i = 0; i < 13; i++) salt[i] = (uint8_t)i;
    uint8_t info[10];
    for (int i = 0; i < 10; i++) info[i] = (uint8_t)(0xf0 + i);
    uint8_t prk[32];
    if_hkdf_extract(IF_HASH_SHA256, salt, 13, ikm, 22, prk);
    check_hex(prk, "077709362c2e32df0ddc3f0dc47bba6390b6c73bb50f9c3122ec844ad7c2b3e5", "hkdf rfc5869 case1 prk");
    if_hkdf(IF_HASH_SHA256, salt, 13, ikm, 22, info, 10, out, 42);
    check_hex(out, "3cb25f25faacd57a90434f64d0362f2a2d2d0a90cf1a5a4c5db02d56ecc4c5bf34007208d5b887185865", "hkdf rfc5869 case1 okm");
    if_hkdf_extract(IF_HASH_SHA256, NULL, 0, ikm, 22, prk);
    check_hex(prk, "19ef24a32c717b167f33a91d6f648bdf96596776afdb6377ac434c1c293ccb04", "hkdf rfc5869 case3 prk");
    if_hkdf(IF_HASH_SHA256, NULL, 0, ikm, 22, NULL, 0, out, 42);
    check_hex(out, "8da4e775a563c18f715f802a063c5a31b8a11f5c5ee1879ec3454e5f3c738d2d9d201395faa4b61a96c8", "hkdf rfc5869 case3 okm");
    unhex("077709362c2e32df0ddc3f0dc47bba6390b6c73bb50f9c3122ec844ad7c2b3e5", prk);
    if_hkdf_expand(IF_HASH_SHA256, prk, (const uint8_t *)"info", 4, out, 100);
    check_hex(out, "361f226d265eff89c12e99459f137e90c0eb67e1aca1379d2217786e06f0c157e96b4a6437658782de3b3d174f79d867f3d5e0390eebbe2a999d3a0eba11ca0b95244e57a032c809c8291e54f5b1a5eea60c39c319c56ac85da956fc443df414329324a3", "hkdf expand 100");
    check(if_hkdf_expand(IF_HASH_SHA256, prk, NULL, 0, out, 255 * 32 + 1) != 0, "hkdf expand too long rejected");
}

static void test_aead(void) {
    uint8_t key[32];
    uint8_t nonce[12];
    uint8_t aad[16];
    unhex("808182838485868788898a8b8c8d8e8f909192939495969798999a9b9c9d9e9f", key);
    unhex("070000004041424344454647", nonce);
    size_t aad_len = unhex("50515253c0c1c2c3c4c5c6c7", aad);
    const char *plain_text = "Ladies and Gentlemen of the class of '99: If I could offer you only one tip for the future, sunscreen would be it.";
    size_t plain_len = strlen(plain_text);
    uint8_t ct[256];
    uint8_t pt[256];
    check(if_chacha20_poly1305_seal(key, nonce, aad, aad_len, (const uint8_t *)plain_text, plain_len, ct) == 0, "chacha seal rfc8439");
    check_hex(ct, "d31a8d34648e60db7b86afbc53ef7ec2a4aded51296e08fea9e2b5a736ee62d63dbea45e8ca9671282fafb69da92728b1a71de0a9e060b2905d6a5b67ecd3b3692ddbd7f2d778b8c9803aee328091b58fab324e4fad675945585808b4831d7bc3ff4def08e4b7a9de576d26586cec64b61161ae10b594f09e26a7e902ecbd0600691", "chacha rfc8439 ct and tag");
    check(if_chacha20_poly1305_open(key, nonce, aad, aad_len, ct, plain_len + 16, pt) == 0 && memcmp(pt, plain_text, plain_len) == 0, "chacha open rfc8439");
    ct[0] ^= 1;
    check(if_chacha20_poly1305_open(key, nonce, aad, aad_len, ct, plain_len + 16, pt) != 0, "chacha tamper rejected");
    ct[0] ^= 1;
    aad[0] ^= 1;
    check(if_chacha20_poly1305_open(key, nonce, aad, aad_len, ct, plain_len + 16, pt) != 0, "chacha aad tamper rejected");
    aad[0] ^= 1;
    check(if_chacha20_poly1305_seal(key, nonce, NULL, 0, NULL, 0, ct) == 0, "chacha empty seal");
    check(if_chacha20_poly1305_open(key, nonce, NULL, 0, ct, 16, pt) == 0, "chacha empty open");
    check(if_chacha20_poly1305_open(key, nonce, NULL, 0, ct, 15, pt) != 0, "chacha short rejected");
    size_t big_len = 100000;
    uint8_t *big = malloc(big_len + 16);
    uint8_t *big_ct = malloc(big_len + 16);
    uint8_t *big_pt = malloc(big_len + 16);
    check(big && big_ct && big_pt, "malloc big aead");
    if (big && big_ct && big_pt) {
        fill_pattern(big, big_len, 12345);
        if_chacha20_poly1305_seal(key, nonce, aad, aad_len, big, big_len, big_ct);
        check(if_chacha20_poly1305_open(key, nonce, aad, aad_len, big_ct, big_len + 16, big_pt) == 0 && memcmp(big, big_pt, big_len) == 0, "chacha 100k roundtrip");
        check(memcmp(big, big_ct, big_len) != 0, "chacha 100k differs");
    }
    free(big);
    free(big_ct);
    free(big_pt);
    uint8_t zero_key[32] = {0};
    uint8_t zero_nonce[12] = {0};
    uint8_t zero_plain[16] = {0};
    check(if_aes_gcm_seal(zero_key, 16, zero_nonce, NULL, 0, zero_plain, 16, ct) == 0, "aes128 gcm seal zero");
    check_hex(ct, "0388dace60b6a392f328c2b971b2fe78ab6e47d42cec13bdf53a67b21257bddf", "aes128 gcm nist zero");
    check(if_aes_gcm_open(zero_key, 16, zero_nonce, NULL, 0, ct, 32, pt) == 0 && memcmp(pt, zero_plain, 16) == 0, "aes128 gcm open zero");
    check(if_aes_gcm_seal(zero_key, 32, zero_nonce, NULL, 0, zero_plain, 16, ct) == 0, "aes256 gcm seal zero");
    check_hex(ct, "cea7403d4d606b6e074ec5d3baf39d18d0d1c8a799996bf0265b98b5d48ab919", "aes256 gcm nist zero");
    uint8_t gcm_key[32];
    uint8_t gcm_nonce[12];
    uint8_t gcm_plain[64];
    uint8_t gcm_aad[32];
    size_t gcm_key_len = unhex("feffe9928665731c6d6a8f9467308308", gcm_key);
    unhex("cafebabefacedbaddecaf888", gcm_nonce);
    size_t gcm_plain_len = unhex("d9313225f88406e5a55909c5aff5269a86a7a9531534f7da2e4c303d8a318a721c3c0c95956809532fcf0e2449a6b525b16aedf5aa0de657ba637b39", gcm_plain);
    size_t gcm_aad_len = unhex("feedfacedeadbeeffeedfacedeadbeefabaddad2", gcm_aad);
    check(if_aes_gcm_seal(gcm_key, gcm_key_len, gcm_nonce, gcm_aad, gcm_aad_len, gcm_plain, gcm_plain_len, ct) == 0, "aes128 gcm seal aad case");
    check_hex(ct, "42831ec2217774244b7221b784d0d49ce3aa212f2c02a4e035c17e2329aca12e21d514b25466931c7d8f6a5aac84aa051ba30b396a0aac973d58e0915bc94fbc3221a5db94fae95ae7121a47", "aes128 gcm nist aad");
    check(if_aes_gcm_open(gcm_key, gcm_key_len, gcm_nonce, gcm_aad, gcm_aad_len, ct, gcm_plain_len + 16, pt) == 0 && memcmp(pt, gcm_plain, gcm_plain_len) == 0, "aes128 gcm open aad case");
    gcm_key_len = unhex("feffe9928665731c6d6a8f9467308308feffe9928665731c6d6a8f9467308308", gcm_key);
    check(if_aes_gcm_seal(gcm_key, gcm_key_len, gcm_nonce, gcm_aad, gcm_aad_len, gcm_plain, gcm_plain_len, ct) == 0, "aes256 gcm seal aad case");
    check_hex(ct, "522dc1f099567d07f47f37a32a84427d643a8cdcbfe5c0c97598a2bd2555d1aa8cb08e48590dbb3da7b08b1056828838c5f61e6393ba7a0abcc9f66276fc6ece0f4e1768cddf8853bb2d551b", "aes256 gcm nist aad");
    check(if_aes_gcm_open(gcm_key, gcm_key_len, gcm_nonce, gcm_aad, gcm_aad_len, ct, gcm_plain_len + 16, pt) == 0 && memcmp(pt, gcm_plain, gcm_plain_len) == 0, "aes256 gcm open aad case");
    ct[gcm_plain_len] ^= 1;
    check(if_aes_gcm_open(gcm_key, gcm_key_len, gcm_nonce, gcm_aad, gcm_aad_len, ct, gcm_plain_len + 16, pt) != 0, "aes gcm tag tamper rejected");
    check(if_aes_gcm_seal(gcm_key, 15, gcm_nonce, NULL, 0, gcm_plain, 16, ct) != 0, "aes gcm bad keylen rejected");
    check(if_aes_gcm_seal(gcm_key, 24, gcm_nonce, NULL, 0, gcm_plain, 16, ct) == 0, "aes192 gcm seal");
    check(if_aes_gcm_open(gcm_key, 24, gcm_nonce, NULL, 0, ct, 32, pt) == 0 && memcmp(pt, gcm_plain, 16) == 0, "aes192 gcm open");
    check(if_aes_gcm_seal(zero_key, 16, zero_nonce, NULL, 0, NULL, 0, ct) == 0, "aes gcm empty seal");
    check_hex(ct, "58e2fccefa7e3061367f1d57a4e7455a", "aes128 gcm empty tag");
}

static void test_x25519(void) {
    uint8_t alice_priv[32], alice_pub[32], bob_pub[32], shared[32], shared2[32];
    unhex("77076d0a7318a57d3c16c17251b26645df4c2f87ebc0992ab177fba51db92c2a", alice_priv);
    check(if_x25519_base(alice_priv, alice_pub) == 0, "x25519 alice base");
    check_hex(alice_pub, "8520f0098930a754748b7ddcb43ef75a0dbf3a0d26381af4eba4a98eaa9b4e6a", "x25519 alice pub rfc7748");
    unhex("de9edb7d7b7dc1b4d35b61c2ece435373f8343c85b78674dadfc7e146f882b4f", bob_pub);
    check(if_x25519(alice_priv, bob_pub, shared) == 0, "x25519 alice shared");
    check_hex(shared, "4a5d9d5ba4ce2de1728e3bf480350f25e07e21c947d19e3376f09b3c1e161742", "x25519 shared rfc7748");
    uint8_t iter_k[32] = {9};
    uint8_t iter_out[32];
    check(if_x25519(iter_k, iter_k, iter_out) == 0, "x25519 iterated one");
    check_hex(iter_out, "422c8e7a6227d7bca1350b3e2bb7279f7897b87bb6854b783c60e80311ae3079", "x25519 iterated vector");
    uint8_t zero_pub[32] = {0};
    check(if_x25519(alice_priv, zero_pub, shared) != 0, "x25519 low order rejected");
    uint8_t priv_a[32], pub_a[32], priv_b[32], pub_b[32];
    check(if_random_bytes(priv_a, 32) == 0 && if_random_bytes(priv_b, 32) == 0, "random key material");
    if_x25519_base(priv_a, pub_a);
    if_x25519_base(priv_b, pub_b);
    check(if_x25519(priv_a, pub_b, shared) == 0 && if_x25519(priv_b, pub_a, shared2) == 0 && memcmp(shared, shared2, 32) == 0, "x25519 random agreement");
    check(memcmp(pub_a, pub_b, 32) != 0, "x25519 random pubs differ");
}

static void test_signatures(void) {
    uint8_t digest[64];
    unhex("ad84fc8823805d3920eb1faa659f3e3c7f912b178b6d6f669c63384be1ed5732", digest);
    uint8_t ec_pub[65];
    unhex("0485db25ee14d3dd355fdf32ffab3d755416c551eb0ced9eb4921e892681c38023f80f806a55ce688a35c4b9431fcda0aa03b1a9382d3ea66103142de70a1d026c", ec_pub);
    uint8_t ec_sig[128];
    size_t ec_sig_len = unhex("30450220041b6d72ed925a2f36ee05a83c78c3ab7a7b307c737c9c397e07c7dc2e175edd0221009755b42d888292df88328fd1cd3766d30ece4dfff3533c883af51b352f7613c3", ec_sig);
    check(if_ecdsa_p256_verify(ec_pub, 65, digest, 32, ec_sig, ec_sig_len) == 0, "ecdsa p256 verify");
    digest[0] ^= 1;
    check(if_ecdsa_p256_verify(ec_pub, 65, digest, 32, ec_sig, ec_sig_len) != 0, "ecdsa p256 wrong digest rejected");
    digest[0] ^= 1;
    ec_sig[ec_sig_len - 1] ^= 1;
    check(if_ecdsa_p256_verify(ec_pub, 65, digest, 32, ec_sig, ec_sig_len) != 0, "ecdsa p256 tampered sig rejected");
    ec_sig[ec_sig_len - 1] ^= 1;
    check(if_ecdsa_p256_verify(ec_pub, 64, digest, 32, ec_sig, ec_sig_len) != 0, "ecdsa p256 bad pubkey len rejected");
    uint8_t digest384[48];
    unhex("e7b18bd4b149d318bb998594b125e1815f2077de23b185cfe7f7a580594c9b2e24122d648f4e53e538086885703a0839", digest384);
    uint8_t ec384_pub[97];
    unhex("04af46511726661d7239e944dedc0db646a2cd58e81aad5b17104bd44ae86ace3c92f06214fcb7d5d6280fdc2cc095fb1164821625cb662a5022b2c488a84ba0d8d17f405f8aee54bb850f461c5ffab7b539d16fe0f3b55c51f49a018f30b088d0", ec384_pub);
    uint8_t ec384_sig[128];
    size_t ec384_sig_len = unhex("3065023038ed9e57dbbff4adcc27beaaa1b6e264c200632586a6812602391e1adb07b3ee42f87288cadb9ec828ef7b16719c9be1023100c82e75cfbc544877259fc5233a0ee49a8cd784ef5980b85661e6c7e06fba315b17f45b1467dc57d753844c478f021a8b", ec384_sig);
    check(if_ecdsa_verify(IF_CURVE_P384, ec384_pub, 97, digest384, 48, ec384_sig, ec384_sig_len) == 0, "ecdsa p384 verify");
    digest384[47] ^= 1;
    check(if_ecdsa_verify(IF_CURVE_P384, ec384_pub, 97, digest384, 48, ec384_sig, ec384_sig_len) != 0, "ecdsa p384 wrong digest rejected");
    uint8_t rsa_n[256];
    unhex("df6918a3e82e93fe06f5f2446679c8463629a24ef2ff4f107d02cd01015ccbbbaddf54da2a6aee03cc4aa9069dc02f32dd38a3fafe3aa32d86ddd0b176006d4500140954b442622e4a6c9a1a3a2fa4978e8065826f06452b3f4fe457693b9e972f200add57648ae413f4dc7bca30f96fecbb270fb8e5011950913bc61ec78d3b9b19aa5bc168823e485d7489fa0329bad4a68f7cd29fc276dbfe6d581ae8b62b697dcae9d653cda3a1e5de8e8e1df32171d9a4d2ce2259777493b763189b35275b6d4ce0ca02b99cdc64ff3fe5de71ac15c0defb4a5097408ffa1f86bf7c0b004e1dfc7df1463b94ca9949e9b27a6b985c7df4b6149cfa7be0953b8066dfc7f7", rsa_n);
    uint8_t rsa_e[3];
    unhex("010001", rsa_e);
    uint8_t rsa_sig[256];
    unhex("d86a0c3d704aaa1ceae868e91dddf25c6ad2ce15be909431e5992dbdaa7cd9142cb45d41e6cfe7d01ff18e39e02b633383b33fce901d8697f93a723924e93820c0ac4e0a44730a4c7ed122d61469221bb0db1894709a253c530072117d1614b15f20855edeba423d37f6c11edcef18a0f1e9caba72a8f37e39bdec3e1c7201545b82d5f386948c88c040a8f29e5d16178601926e0c5ede6cd06102bb5f380e9bc699ab8256bba75f1f496e1e603762579be0d80499c005a3794d6a920321bda6c99a1fd63cd8a9c83534f45963f5c224cdd66d47fe8140d1625bc0292686a884ae32e7f9115e491473560662c793cd0f0c6e9c7142a38891c5599d7ffdda3d34", rsa_sig);
    check(if_rsa_pkcs1_verify(IF_HASH_SHA256, rsa_n, 256, rsa_e, 3, digest, 32, rsa_sig, 256) == 0, "rsa pkcs1 sha256 verify");
    digest[31] ^= 1;
    check(if_rsa_pkcs1_verify(IF_HASH_SHA256, rsa_n, 256, rsa_e, 3, digest, 32, rsa_sig, 256) != 0, "rsa pkcs1 wrong digest rejected");
    digest[31] ^= 1;
    rsa_sig[255] ^= 1;
    check(if_rsa_pkcs1_verify(IF_HASH_SHA256, rsa_n, 256, rsa_e, 3, digest, 32, rsa_sig, 256) != 0, "rsa pkcs1 tampered rejected");
    rsa_sig[255] ^= 1;
    uint8_t pss_sig[256];
    unhex("3e9b01f1cac62c467b3a31d9b09596700f7d387ab72bf91e97110839ec026d421817f8ed620ffb1cd034182d13b676381821f2737e00d280a1238a67d1b4c4866e4e469f359ec9ce3137ec5cae23b952601cdd35a1ff3ea73896e9e8a6ef3d5f48ef15e61888de24044711547f0ef9423cead200f301a91f198f3e7edc8a940449e44ff65fc522a65c568116a855edb610076a4223224a66c8fe4375f83745e88b6655e221c595782d7ed5bc89e80f38844ab44206a6451b4e79fcda43a889089a1deabef389d1228b29b1aa11f8176fa5ed64fb617ed4b8c7daa47e493091ff5cc8263f015114c7b5118c43ab18c5a54b5f7d7434d292d6f3571f30bb870514", pss_sig);
    check(if_rsa_pss_verify(IF_HASH_SHA256, IF_HASH_SHA256, 32, rsa_n, 256, rsa_e, 3, digest, 32, pss_sig, 256) == 0, "rsa pss sha256 verify");
    check(if_rsa_pss_verify(IF_HASH_SHA256, IF_HASH_SHA256, 16, rsa_n, 256, rsa_e, 3, digest, 32, pss_sig, 256) != 0, "rsa pss wrong salt len rejected");
    digest[0] ^= 1;
    check(if_rsa_pss_verify(IF_HASH_SHA256, IF_HASH_SHA256, 32, rsa_n, 256, rsa_e, 3, digest, 32, pss_sig, 256) != 0, "rsa pss wrong digest rejected");
    digest[0] ^= 1;
    uint8_t pss384_sig[256];
    unhex("37a878c00082543312dc29146fffa4ff9de02387348107e4f2dead28e8a580e413110119960ecb3f75ae4a937540bee3a358aad76e5e4fb2cb52d32fede8f7e664e79d44ad65d4f88f786ba51bf45065f0ab88b191447c9ab58fd3298e55ec9f1702165ed01a8acc617ee52ecab613f81d54a3776f22fe23c06e46a145ab3be5f33d9714dcfd7b95f78ad8612d68248f1731d769843e800ecbbb406c6b596bda7eedfac617af795c1f3bc7e2f5ccc1c808d1fe1d535b7a3e8cdb190a10a7fb69903b569a94e30b39813db10516ba4dcf17fafa1c563bd0c1758deb2a3c35e1801e59be67706756bf4998b34cffeeb2bd5ee46ebc51679fd95b644545f70d252c", pss384_sig);
    unhex("e7b18bd4b149d318bb998594b125e1815f2077de23b185cfe7f7a580594c9b2e24122d648f4e53e538086885703a0839", digest384);
    check(if_rsa_pss_verify(IF_HASH_SHA384, IF_HASH_SHA384, 48, rsa_n, 256, rsa_e, 3, digest384, 48, pss384_sig, 256) == 0, "rsa pss sha384 verify");
}

static void test_misc_record_keyschedule(void) {
    uint8_t a[32], b[32];
    fill_pattern(a, 32, 777);
    memcpy(b, a, 32);
    check(if_ct_equal(a, b, 32), "ct equal same");
    b[31] ^= 1;
    check(!if_ct_equal(a, b, 32), "ct equal different");
    check(if_ct_equal(a, b, 0), "ct equal empty");
    uint8_t rnd1[32], rnd2[32];
    check(if_random_bytes(rnd1, 32) == 0 && if_random_bytes(rnd2, 32) == 0, "random bytes ok");
    check(memcmp(rnd1, rnd2, 32) != 0, "random bytes differ");
    if_secure_zero(rnd1, 32);
    bool all_zero = true;
    for (int i = 0; i < 32; i++) if (rnd1[i] != 0) all_zero = false;
    check(all_zero, "secure zero");
    uint8_t secret[32];
    for (int i = 0; i < 32; i++) secret[i] = (uint8_t)i;
    uint8_t out[64];
    check(if_tls_expand_label(IF_HASH_SHA256, secret, "key", NULL, 0, out, 16) == 0, "expand label key rc");
    check_hex(out, "9c9783cf77ea32d44f369da41f19f3cc", "expand label key value");
    check(if_tls_expand_label(IF_HASH_SHA256, secret, "iv", NULL, 0, out, 12) == 0, "expand label iv rc");
    check_hex(out, "2f41c846a431a163814bcd71", "expand label iv value");
    uint8_t empty_hash[32];
    if_sha256((const uint8_t *)"", 0, empty_hash);
    check(if_tls_derive_secret(IF_HASH_SHA256, secret, "c hs traffic", empty_hash, out) == 0, "derive secret rc");
    check_hex(out, "5cc680aeef984d7ae6838d813500458e3139c6b086dce3a9ab59a70ef3d1745f", "derive secret value");
    check(if_tls_finished_verify_data(IF_HASH_SHA256, secret, empty_hash, out) == 0, "finished verify data rc");
    check_hex(out, "709c7afcacb84069e1c7d3f1e83571fe3c2891f026360af8bad8ab16fb872314", "finished verify data value");
    uint8_t traffic_key[32], traffic_iv[12];
    check(if_tls_traffic_keys(IF_HASH_SHA256, IF_AEAD_AES128_GCM, secret, traffic_key, traffic_iv) == 0, "traffic keys rc");
    check_hex(traffic_key, "9c9783cf77ea32d44f369da41f19f3cc", "traffic key value");
    check_hex(traffic_iv, "2f41c846a431a163814bcd71", "traffic iv value");
    const char *names[3] = {"aes128 record", "aes256 record", "chacha record"};
    for (int kind = 0; kind < 3; kind++) {
        uint8_t key[32];
        uint8_t iv[12];
        fill_pattern(key, 32, 1000 + (unsigned)kind);
        fill_pattern(iv, 12, 2000 + (unsigned)kind);
        const char *msg = "record layer round trip payload";
        size_t msg_len = strlen(msg);
        uint8_t record[512];
        size_t record_len = 0;
        check(if_tls_record_seal(kind, key, iv, 7, 23, (const uint8_t *)msg, msg_len, record, &record_len) == 0, names[kind]);
        check(record_len == 5 + msg_len + 1 + 16 && record[0] == 23 && record[1] == 3 && record[2] == 3, "record header shape");
        uint8_t opened[512];
        size_t opened_len = 0;
        int opened_type = 0;
        check(if_tls_record_open(kind, key, iv, 7, record, record_len, opened, &opened_len, &opened_type) == 0 && opened_len == msg_len && opened_type == 23 && memcmp(opened, msg, msg_len) == 0, "record open roundtrip");
        check(if_tls_record_open(kind, key, iv, 8, record, record_len, opened, &opened_len, &opened_type) != 0, "record wrong seq rejected");
        record[10] ^= 1;
        check(if_tls_record_open(kind, key, iv, 7, record, record_len, opened, &opened_len, &opened_type) != 0, "record tamper rejected");
        record[10] ^= 1;
        record[3] ^= 1;
        check(if_tls_record_open(kind, key, iv, 7, record, record_len, opened, &opened_len, &opened_type) != 0, "record aad tamper rejected");
    }
    uint8_t key[32] = {1};
    uint8_t iv[12] = {2};
    uint8_t record[64];
    size_t record_len = 0;
    check(if_tls_record_seal(IF_AEAD_CHACHA20_POLY1305, key, iv, 0, 21, (const uint8_t *)"\x01\x00", 2, record, &record_len) == 0, "record close notify seal");
    uint8_t opened[64];
    size_t opened_len = 0;
    int opened_type = 0;
    check(if_tls_record_open(IF_AEAD_CHACHA20_POLY1305, key, iv, 0, record, record_len, opened, &opened_len, &opened_type) == 0 && opened_type == 21 && opened_len == 2, "record close notify open");
    check(if_tls_record_seal(0, key, iv, 0, 23, (const uint8_t *)"x", 16385, record, &record_len) != 0, "record oversize rejected");
}

static void test_hostname(void) {
    check(if_x509_hostname_matches("localhost", "localhost"), "hostname exact");
    check(if_x509_hostname_matches("LOCALHOST", "localhost"), "hostname case insensitive");
    check(!if_x509_hostname_matches("localhost", "example.com"), "hostname mismatch");
    check(if_x509_hostname_matches("*.example.com", "www.example.com"), "hostname wildcard");
    check(!if_x509_hostname_matches("*.example.com", "example.com"), "hostname wildcard apex rejected");
    check(!if_x509_hostname_matches("*.example.com", "a.b.example.com"), "hostname wildcard multi label rejected");
    check(!if_x509_hostname_matches("w*.example.com", "www.example.com"), "hostname partial wildcard rejected");
    check(!if_x509_hostname_matches("", "localhost"), "hostname empty pattern rejected");
    check(!if_x509_hostname_matches("localhost", ""), "hostname empty host rejected");
}

static uint8_t *read_file(const char *path, size_t *out_len) {
    FILE *f = fopen(path, "rb");
    if (!f) return NULL;
    fseek(f, 0, SEEK_END);
    long size = ftell(f);
    fseek(f, 0, SEEK_SET);
    if (size < 0) {
        fclose(f);
        return NULL;
    }
    uint8_t *buf = malloc((size_t)size + 1);
    if (!buf) {
        fclose(f);
        return NULL;
    }
    if (size > 0 && fread(buf, 1, (size_t)size, f) != (size_t)size) {
        free(buf);
        fclose(f);
        return NULL;
    }
    fclose(f);
    buf[size] = 0;
    *out_len = (size_t)size;
    return buf;
}
static bool write_text_file(const char *path, const char *text) {
    FILE *f = fopen(path, "w");
    if (!f) return false;
    fputs(text, f);
    fclose(f);
    return true;
}
static bool run_cmd(const char *cmd) {
    int rc = system(cmd);
    return rc == 0;
}
static void join_path(char *out, size_t cap, const char *dir, const char *name) {
    snprintf(out, cap, "%s/%s", dir, name);
}

static char g_dir[256];
static int g_port_counter = 0;
static bool generate_certs(void) {
    char tmpl[] = "/tmp/if_tls_test_XXXXXX";
    char *dir = mkdtemp(tmpl);
    if (!dir) return false;
    snprintf(g_dir, sizeof(g_dir), "%s", dir);
    char leaf_ext[512], inter_ext[512];
    join_path(leaf_ext, sizeof(leaf_ext), g_dir, "leaf_ext.cnf");
    join_path(inter_ext, sizeof(inter_ext), g_dir, "inter_ext.cnf");
    if (!write_text_file(leaf_ext, "subjectAltName=DNS:localhost,IP:127.0.0.1\nbasicConstraints=critical,CA:false\nkeyUsage=critical,digitalSignature\nextendedKeyUsage=serverAuth\n")) return false;
    if (!write_text_file(inter_ext, "basicConstraints=critical,CA:true,pathlen:0\nkeyUsage=critical,keyCertSign,cRLSign\n")) return false;
    char cmd[4096];
    const char *ca_ext = "-addext basicConstraints=critical,CA:true -addext keyUsage=critical,keyCertSign,cRLSign";
    snprintf(cmd, sizeof(cmd), "openssl req -x509 -newkey rsa:2048 -keyout %s/ca.key -out %s/ca.pem -days 365 -nodes -subj /CN=IllcaTestCA %s >/dev/null 2>&1", g_dir, g_dir, ca_ext);
    if (!run_cmd(cmd)) return false;
    snprintf(cmd, sizeof(cmd), "openssl req -x509 -newkey rsa:2048 -keyout %s/ca2.key -out %s/ca2.pem -days 365 -nodes -subj /CN=OtherCA %s >/dev/null 2>&1", g_dir, g_dir, ca_ext);
    if (!run_cmd(cmd)) return false;
    snprintf(cmd, sizeof(cmd), "openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -keyout %s/ec_ca.key -out %s/ec_ca.pem -days 365 -nodes -subj /CN=IllcaEcCA %s >/dev/null 2>&1", g_dir, g_dir, ca_ext);
    if (!run_cmd(cmd)) return false;
    snprintf(cmd, sizeof(cmd), "openssl req -newkey rsa:2048 -keyout %s/leaf.key -out %s/leaf.csr -nodes -subj /CN=localhost >/dev/null 2>&1 && openssl x509 -req -in %s/leaf.csr -CA %s/ca.pem -CAkey %s/ca.key -CAcreateserial -out %s/leaf.pem -days 365 -extfile %s >/dev/null 2>&1", g_dir, g_dir, g_dir, g_dir, g_dir, g_dir, leaf_ext);
    if (!run_cmd(cmd)) return false;
    snprintf(cmd, sizeof(cmd), "openssl req -newkey ec -pkeyopt ec_paramgen_curve:P-256 -keyout %s/ec_leaf.key -out %s/ec_leaf.csr -nodes -subj /CN=localhost >/dev/null 2>&1 && openssl x509 -req -in %s/ec_leaf.csr -CA %s/ec_ca.pem -CAkey %s/ec_ca.key -CAcreateserial -out %s/ec_leaf.pem -days 365 -extfile %s >/dev/null 2>&1", g_dir, g_dir, g_dir, g_dir, g_dir, g_dir, leaf_ext);
    if (!run_cmd(cmd)) return false;
    snprintf(cmd, sizeof(cmd), "openssl req -newkey rsa:2048 -keyout %s/inter.key -out %s/inter.csr -nodes -subj /CN=IllcaIntermediate >/dev/null 2>&1 && openssl x509 -req -in %s/inter.csr -CA %s/ca.pem -CAkey %s/ca.key -CAcreateserial -out %s/inter.pem -days 365 -extfile %s >/dev/null 2>&1", g_dir, g_dir, g_dir, g_dir, g_dir, g_dir, inter_ext);
    if (!run_cmd(cmd)) return false;
    snprintf(cmd, sizeof(cmd), "openssl req -newkey rsa:2048 -keyout %s/leaf2.key -out %s/leaf2.csr -nodes -subj /CN=localhost >/dev/null 2>&1 && openssl x509 -req -in %s/leaf2.csr -CA %s/inter.pem -CAkey %s/inter.key -CAcreateserial -out %s/leaf2.pem -days 365 -extfile %s >/dev/null 2>&1", g_dir, g_dir, g_dir, g_dir, g_dir, g_dir, leaf_ext);
    if (!run_cmd(cmd)) return false;
    snprintf(cmd, sizeof(cmd), "cat %s/leaf2.pem %s/inter.pem > %s/chain.pem && openssl x509 -in %s/leaf.pem -outform DER -out %s/leaf.der && openssl x509 -in %s/ca.pem -outform DER -out %s/ca.der", g_dir, g_dir, g_dir, g_dir, g_dir, g_dir, g_dir);
    if (!run_cmd(cmd)) return false;
    return true;
}

static void test_certificates(void) {
    char path[512];
    size_t leaf_len = 0, ca_len = 0, ca2_len = 0, ec_leaf_len = 0, ec_ca_len = 0, chain_len = 0, leaf2_len = 0;
    join_path(path, sizeof(path), g_dir, "leaf.pem");
    uint8_t *leaf = read_file(path, &leaf_len);
    join_path(path, sizeof(path), g_dir, "ca.pem");
    uint8_t *ca = read_file(path, &ca_len);
    join_path(path, sizeof(path), g_dir, "ca2.pem");
    uint8_t *ca2 = read_file(path, &ca2_len);
    join_path(path, sizeof(path), g_dir, "ec_leaf.pem");
    uint8_t *ec_leaf = read_file(path, &ec_leaf_len);
    join_path(path, sizeof(path), g_dir, "ec_ca.pem");
    uint8_t *ec_ca = read_file(path, &ec_ca_len);
    join_path(path, sizeof(path), g_dir, "chain.pem");
    uint8_t *chain = read_file(path, &chain_len);
    join_path(path, sizeof(path), g_dir, "leaf2.pem");
    uint8_t *leaf2 = read_file(path, &leaf2_len);
    check(leaf && ca && ca2 && ec_leaf && ec_ca && chain && leaf2, "cert files readable");
    if (!leaf || !ca || !ca2 || !ec_leaf || !ec_ca || !chain || !leaf2) return;
    char err[256];
    int64_t now = (int64_t)time(NULL);
    check(if_x509_verify_pem(leaf, leaf_len, ca, ca_len, "localhost", now, err, sizeof(err)) == 0, "x509 rsa chain valid");
    check(if_x509_verify_pem(leaf, leaf_len, ca, ca_len, "127.0.0.1", now, err, sizeof(err)) == 0, "x509 ip san valid");
    check(if_x509_verify_pem(ec_leaf, ec_leaf_len, ec_ca, ec_ca_len, "localhost", now, err, sizeof(err)) == 0, "x509 ecdsa chain valid");
    check(if_x509_verify_pem(chain, chain_len, ca, ca_len, "localhost", now, err, sizeof(err)) == 0, "x509 intermediate chain valid");
    check(if_x509_verify_pem(leaf2, leaf2_len, ca, ca_len, "localhost", now, err, sizeof(err)) != 0, "x509 missing intermediate rejected");
    check(if_x509_verify_pem(leaf, leaf_len, ca, ca_len, "wrong.example", now, err, sizeof(err)) != 0, "x509 hostname mismatch rejected");
    check(strstr(err, "hostname") != NULL, "x509 hostname error message");
    check(if_x509_verify_pem(leaf, leaf_len, ca, ca_len, "localhost", now + 400LL * 86400, err, sizeof(err)) != 0, "x509 expired rejected");
    check(strstr(err, "expired") != NULL, "x509 expired error message");
    check(if_x509_verify_pem(leaf, leaf_len, ca, ca_len, "localhost", 1000000000LL, err, sizeof(err)) != 0, "x509 not yet valid rejected");
    check(if_x509_verify_pem(leaf, leaf_len, ca2, ca2_len, "localhost", now, err, sizeof(err)) != 0, "x509 wrong ca rejected");
    check(if_x509_verify_pem(ec_leaf, ec_leaf_len, ca, ca_len, "localhost", now, err, sizeof(err)) != 0, "x509 ec leaf wrong ca rejected");
    size_t leaf_der_len = 0, ca_der_len = 0;
    join_path(path, sizeof(path), g_dir, "leaf.der");
    uint8_t *leaf_der = read_file(path, &leaf_der_len);
    join_path(path, sizeof(path), g_dir, "ca.der");
    uint8_t *ca_der = read_file(path, &ca_der_len);
    check(leaf_der && ca_der, "cert der readable");
    if (leaf_der && ca_der) {
        check(if_x509_verify(leaf_der, leaf_der_len, ca_der, ca_der_len, "localhost", now, err, sizeof(err)) == 0, "x509 der chain valid");
        leaf_der[leaf_der_len - 1] ^= 1;
        check(if_x509_verify(leaf_der, leaf_der_len, ca_der, ca_der_len, "localhost", now, err, sizeof(err)) != 0, "x509 tampered signature rejected");
        leaf_der[leaf_der_len - 1] ^= 1;
        leaf_der[20] ^= 1;
        check(if_x509_verify(leaf_der, leaf_der_len, ca_der, ca_der_len, "localhost", now, err, sizeof(err)) != 0, "x509 tampered tbs rejected");
    }
    free(leaf);
    free(ca);
    free(ca2);
    free(ec_leaf);
    free(ec_ca);
    free(chain);
    free(leaf2);
    free(leaf_der);
    free(ca_der);
}

static pid_t start_server(const char *cert, const char *key, const char *ca, const char *ciphersuite, const char *groups, int *out_port) {
    int port = 22000 + (int)(getpid() % 5000) + g_port_counter * 17;
    g_port_counter++;
    *out_port = port;
    pid_t pid = fork();
    if (pid == 0) {
        int devnull = open("/dev/null", O_WRONLY);
        if (devnull >= 0) {
            dup2(devnull, 1);
            dup2(devnull, 2);
        }
        char port_str[16];
        snprintf(port_str, sizeof(port_str), "%d", port);
        if (groups) {
            execlp("openssl", "openssl", "s_server", "-accept", port_str, "-cert", cert, "-key", key, "-CAfile", ca, "-www", "-naccept", "1", "-tls1_3", "-ciphersuites", ciphersuite, "-groups", groups, "-alpn", "http/1.1", (char *)NULL);
        } else {
            execlp("openssl", "openssl", "s_server", "-accept", port_str, "-cert", cert, "-key", key, "-CAfile", ca, "-www", "-naccept", "1", "-tls1_3", "-ciphersuites", ciphersuite, "-alpn", "http/1.1", (char *)NULL);
        }
        _exit(127);
    }
    struct timespec ts = {0, 300000000}; nanosleep(&ts, NULL);
    return pid;
}
static void stop_server(pid_t pid) {
    if (pid <= 0) return;
    for (int i = 0; i < 30; i++) {
        int status = 0;
        pid_t r = waitpid(pid, &status, WNOHANG);
        if (r == pid) return;
        struct timespec ts = {0, 100000000}; nanosleep(&ts, NULL);
    }
    kill(pid, SIGTERM);
    for (int i = 0; i < 10; i++) {
        int status = 0;
        pid_t r = waitpid(pid, &status, WNOHANG);
        if (r == pid) return;
        struct timespec ts = {0, 100000000}; nanosleep(&ts, NULL);
    }
    kill(pid, SIGKILL);
    int status = 0;
    waitpid(pid, &status, 0);
}
static void tls_server_test(const char *cert_name, const char *key_name, const char *ca_name, const char *anchor_name, const char *ciphersuite, int expected_suite, const char *groups, const char *hostname, int64_t now_override, bool expect_success, const char *name) {
    char cert[512], key[512], ca[512], anchor_path[512];
    join_path(cert, sizeof(cert), g_dir, cert_name);
    join_path(key, sizeof(key), g_dir, key_name);
    join_path(ca, sizeof(ca), g_dir, ca_name);
    join_path(anchor_path, sizeof(anchor_path), g_dir, anchor_name);
    size_t anchor_len = 0;
    uint8_t *anchor = read_file(anchor_path, &anchor_len);
    check(anchor != NULL, "tls anchor readable");
    if (!anchor) return;
    int port = 0;
    pid_t pid = start_server(cert, key, ca, ciphersuite, groups, &port);
    check(pid > 0, "tls server started");
    IllcaTlsOptions opts;
    memset(&opts, 0, sizeof(opts));
    opts.hostname = hostname;
    opts.alpn = "http/1.1";
    opts.ca_pem = anchor;
    opts.ca_pem_len = anchor_len;
    opts.now_unix = now_override;
    opts.timeout_ms = 5000;
    IllcaTlsConn *conn = NULL;
    char err[256] = {0};
    int rc = if_tls_connect("127.0.0.1", port, &opts, &conn, err, sizeof(err));
    if (!expect_success) {
        check(rc != 0 && conn == NULL, name);
        printf("expected failure %s rc=%d err=%s\n", name, rc, err);
        stop_server(pid);
        free(anchor);
        return;
    }
    if (rc != 0) printf("tls connect failed %s rc=%d err=%s\n", name, rc, err);
    check(rc == 0 && conn != NULL, name);
    if (rc != 0 || !conn) {
        stop_server(pid);
        free(anchor);
        return;
    }
    check(if_tls_cipher_suite(conn) == expected_suite, "tls negotiated suite");
    check(if_tls_version(conn) == 0x0304, "tls version 1.3");
    const char *alpn = if_tls_alpn(conn);
    check(alpn && strcmp(alpn, "http/1.1") == 0, "tls alpn http/1.1");
    const char *peer = if_tls_peer_name(conn);
    check(peer && strcmp(peer, "localhost") == 0, "tls peer name");
    const char *request = "GET / HTTP/1.0\r\nHost: localhost\r\n\r\n";
    ssize_t written = if_tls_write(conn, (const uint8_t *)request, strlen(request));
    check(written == (ssize_t)strlen(request), "tls http request written");
    char response[65536];
    size_t total = 0;
    while (total + 1 < sizeof(response)) {
        ssize_t n = if_tls_read(conn, (uint8_t *)response + total, sizeof(response) - total - 1);
        if (n <= 0) break;
        total += (size_t)n;
        response[total] = 0;
        if (strstr(response, "</html>") || strstr(response, "</HTML>")) break;
    }
    response[total] = 0;
    check(total > 0, "tls http response received");
    check(strstr(response, "HTTP") != NULL, "tls http response status line");
    check(strstr(response, "200") != NULL, "tls http response 200");
    if_tls_close(conn);
    stop_server(pid);
    free(anchor);
}
static void test_tls_servers(void) {
    tls_server_test("leaf.pem", "leaf.key", "ca.pem", "ca.pem", "TLS_AES_128_GCM_SHA256", 0x1301, NULL, "localhost", 0, true, "tls rsa aes128 handshake and http");
    tls_server_test("leaf.pem", "leaf.key", "ca.pem", "ca.pem", "TLS_AES_256_GCM_SHA384", 0x1302, NULL, "localhost", 0, true, "tls rsa aes256 handshake and http");
    tls_server_test("leaf.pem", "leaf.key", "ca.pem", "ca.pem", "TLS_CHACHA20_POLY1305_SHA256", 0x1303, NULL, "localhost", 0, true, "tls rsa chacha handshake and http");
    tls_server_test("ec_leaf.pem", "ec_leaf.key", "ec_ca.pem", "ec_ca.pem", "TLS_AES_128_GCM_SHA256", 0x1301, NULL, "localhost", 0, true, "tls ecdsa aes128 handshake and http");
    tls_server_test("ec_leaf.pem", "ec_leaf.key", "ec_ca.pem", "ec_ca.pem", "TLS_CHACHA20_POLY1305_SHA256", 0x1303, NULL, "localhost", 0, true, "tls ecdsa chacha handshake and http");
    tls_server_test("leaf.pem", "leaf.key", "ca.pem", "ca.pem", "TLS_AES_128_GCM_SHA256", 0x1301, "P-256", "localhost", 0, true, "tls hello retry request p256 handshake and http");
    tls_server_test("leaf2.pem", "leaf2.key", "inter.pem", "ca.pem", "TLS_AES_128_GCM_SHA256", 0x1301, NULL, "localhost", 0, true, "tls intermediate chain handshake and http");
    tls_server_test("leaf.pem", "leaf.key", "ca.pem", "ca2.pem", "TLS_AES_128_GCM_SHA256", 0x1301, NULL, "localhost", 0, false, "tls wrong ca rejected");
    tls_server_test("leaf.pem", "leaf.key", "ca.pem", "ca.pem", "TLS_AES_128_GCM_SHA256", 0x1301, NULL, "wrong.example", 0, false, "tls hostname mismatch rejected");
    int64_t future = (int64_t)time(NULL) + 400LL * 86400;
    tls_server_test("leaf.pem", "leaf.key", "ca.pem", "ca.pem", "TLS_AES_128_GCM_SHA256", 0x1301, NULL, "localhost", future, false, "tls expired cert rejected");
}

int main(void) {
    test_hashes();
    test_hmac_hkdf();
    test_aead();
    test_x25519();
    test_signatures();
    test_misc_record_keyschedule();
    test_hostname();
    if (system("command -v openssl >/dev/null 2>&1") == 0) {
        check(generate_certs(), "openssl test certificates generated");
        test_certificates();
        test_tls_servers();
    } else {
        printf("SKIP openssl not found: certificate generation and live TLS server tests not run\n");
    }
    printf("checks=%d failures=%d\n", checks, failures);
    return failures == 0 ? 0 : 1;
}
