#define _DEFAULT_SOURCE 1
#define _POSIX_C_SOURCE 200809L
#include <sys/time.h>
#include "illca.h"
#include <arpa/inet.h>
#include <netinet/in.h>
#include <pthread.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <unistd.h>

static int checks = 0;
static int failures = 0;
#define CHECK(cond, msg) do { checks++; if (!(cond)) { failures++; fprintf(stderr, "FAIL %s:%d %s\n", __FILE__, __LINE__, msg); } } while (0)

int if_sha1(const unsigned char *data, size_t len, unsigned char *out);
int if_md5(const unsigned char *data, size_t len, unsigned char *out);
int if_aes_cbc_encrypt(const unsigned char *key, size_t key_len, const unsigned char *iv, const unsigned char *input, unsigned char *out, size_t len);
int if_aes_cbc_decrypt(const unsigned char *key, size_t key_len, const unsigned char *iv, const unsigned char *input, unsigned char *out, size_t len);
int if_hpke_derive_key_pair(const unsigned char *ikm, size_t ikm_len, unsigned char *sk_out, unsigned char *pk_out);
int if_hpke_seal_base(int aead_id, const unsigned char *pk_r, const unsigned char *info, size_t info_len, const unsigned char *aad, size_t aad_len, const unsigned char *plain, size_t plain_len, unsigned char *enc_out, unsigned char *ct_out);
int if_hpke_open_base(int aead_id, const unsigned char *sk_r, const unsigned char *enc, const unsigned char *info, size_t info_len, const unsigned char *aad, size_t aad_len, const unsigned char *ct, size_t ct_len, unsigned char *plain_out);
void if_http_cache_clear(void);
size_t if_http_cache_count(void);

typedef struct { const char *name; const char *value; bool never_index; } Net2Header;
typedef struct { char *name; char *value; } Net2OwnedHeader;
void if_net2_headers_free(Net2OwnedHeader *headers, size_t count);
int if_hpack_encode(void *encoder, const Net2Header *headers, size_t count, bool use_huffman, unsigned char *out, size_t cap, size_t *out_len);
void *if_hpack_encoder_new(size_t table_size);
void if_hpack_encoder_destroy(void *encoder);
int if_h2_frame_encode(unsigned char frame_type, unsigned char flags, uint32_t stream_id, const unsigned char *payload, size_t payload_len, unsigned char *out, size_t cap, size_t *out_len);
typedef struct { uint32_t length; unsigned char frame_type; unsigned char flags; uint32_t stream_id; size_t header_len; const unsigned char *payload; } H2FrameView;
int if_h2_frame_parse(const unsigned char *data, size_t len, H2FrameView *out, size_t *consumed);
void *if_h2_header_block_new(size_t max);
void if_h2_header_block_destroy(void *state);
int if_h2_header_block_feed(void *state, const H2FrameView *frame, const unsigned char **out_block, size_t *out_len, uint32_t *out_stream, bool *out_end_stream, uint32_t *out_promised);

void *if_qpack_encoder_new(size_t capacity);
void if_qpack_encoder_destroy(void *enc);
int if_qpack_encode_state(void *enc, const Net2Header *headers, size_t count, bool use_huffman, unsigned char *out, size_t cap, size_t *out_len, unsigned char *stream_out, size_t stream_cap, size_t *stream_len);
int if_qpack_encoder_on_decoder_data(void *enc, const unsigned char *data, size_t len);
void *if_qpack_decoder_new(size_t capacity);
void if_qpack_decoder_destroy(void *dec);
int if_qpack_decoder_on_encoder_data(void *dec, const unsigned char *data, size_t len);
uint64_t if_qpack_decoder_insert_count(const void *dec);
int if_qpack_decode_state(void *dec, const unsigned char *data, size_t len, uint64_t stream_id, Net2OwnedHeader **out_headers, size_t *out_count, unsigned char *ack_out, size_t ack_cap, size_t *ack_len);

typedef struct { int kind; unsigned char key[32]; size_t key_len; unsigned char iv[12]; unsigned char hp_key[32]; size_t hp_key_len; } QuicKeys;
int if_quic_initial_keys(const unsigned char *dcid, size_t dcid_len, QuicKeys *client_keys, QuicKeys *server_keys);
int if_quic_keys_from_secret(const unsigned char *secret, size_t secret_len, int kind, QuicKeys *out);
int if_quic_packet_protect(const QuicKeys *keys, const unsigned char *header, size_t header_len, size_t pn_offset, uint64_t packet_number, const unsigned char *payload, size_t payload_len, unsigned char *out, size_t cap, size_t *out_len);
int if_quic_packet_unprotect(const QuicKeys *keys, const unsigned char *packet, size_t packet_len, size_t pn_offset, uint64_t largest_received, bool have_largest, unsigned char *out_payload, size_t cap, size_t *out_len, uint64_t *out_packet_number, size_t *out_header_len);
void *if_quic_sender_new(uint64_t max_datagram);
void if_quic_sender_destroy(void *sender);
int if_quic_sender_on_sent(void *sender, uint64_t pn, size_t bytes, bool ack_eliciting, bool in_flight, uint64_t now_us);
int if_quic_sender_on_ack(void *sender, uint64_t largest_ack, uint64_t ack_delay_us, const uint64_t *ranges, size_t range_count, uint64_t now_us, uint64_t *out_acked, uint64_t *out_lost);
int if_quic_sender_on_loss_timeout(void *sender, uint64_t now_us, uint64_t *out_lost);
bool if_quic_sender_can_send(const void *sender, size_t bytes);
uint64_t if_quic_sender_loss_time(const void *sender);
typedef struct { uint64_t cwnd; uint64_t ssthresh; uint64_t bytes_in_flight; uint64_t smoothed_rtt_us; uint64_t rttvar_us; uint64_t min_rtt_us; uint64_t latest_rtt_us; uint64_t pto_us; uint64_t pacing_rate_bytes_per_sec; int64_t largest_acked; uint64_t acked_packets; uint64_t lost_packets; uint64_t acked_bytes; uint64_t lost_bytes; bool in_recovery; } QuicSenderStats;
int if_quic_sender_stats(const void *sender, QuicSenderStats *out);
void *if_quic_ack_tracker_new(void);
void if_quic_ack_tracker_destroy(void *tracker);
bool if_quic_ack_tracker_on_packet(void *tracker, uint64_t pn, bool ack_eliciting, uint64_t now_us);
bool if_quic_ack_tracker_should_ack(const void *tracker, uint64_t now_us, uint64_t max_ack_delay_us);
int if_quic_ack_tracker_encode(void *tracker, uint64_t now_us, uint64_t ack_delay_exponent, unsigned char *out, size_t cap, size_t *out_len);
void *if_quic_recv_stream_new(size_t max_data);
void if_quic_recv_stream_destroy(void *stream);
int if_quic_recv_stream_insert(void *stream, uint64_t offset, const unsigned char *data, size_t len, bool fin);
int if_quic_recv_stream_read(void *stream, unsigned char *out, size_t cap, size_t *out_len, bool *out_fin);
size_t if_quic_recv_stream_contiguous(const void *stream);

typedef struct { bool enabled; bool client_no_context_takeover; bool server_no_context_takeover; unsigned char client_max_window_bits; unsigned char server_max_window_bits; } WsPmdParams;
typedef struct { bool fin; unsigned char rsv; unsigned char opcode; bool masked; uint64_t payload_len; unsigned char mask_key[4]; size_t header_len; } WsFrame;
int if_ws_pmd_parse(const char *value, WsPmdParams *params);
void *if_ws_pmd_new(const WsPmdParams *params, bool is_client, size_t max_message);
void if_ws_pmd_destroy(void *state);
int if_ws_pmd_compress(void *state, const unsigned char *data, size_t len, unsigned char **out_data, size_t *out_len);
int if_ws_pmd_decompress(void *state, const unsigned char *data, size_t len, unsigned char **out_data, size_t *out_len);
int if_ws_frame_encode_rsv(unsigned char opcode, bool fin, unsigned char rsv, const unsigned char *payload, size_t payload_len, const unsigned char *mask_key, unsigned char *out, size_t cap, size_t *out_len);
int if_ws_frame_parse_ex(const unsigned char *data, size_t len, WsFrame *out, bool allow_rsv1);
int if_ws_frame_payload(const unsigned char *data, size_t len, const WsFrame *frame, unsigned char *out, size_t cap, size_t *out_len, size_t *consumed);
void *if_ws_assembler_new(size_t max_message);
void if_ws_assembler_destroy(void *a);
int if_ws_assembler_set_pmd(void *a, const WsPmdParams *params, bool is_client);
int if_ws_assembler_feed(void *a, const WsFrame *frame, const unsigned char *payload, size_t payload_len, unsigned char *out_opcode, const unsigned char **out_data, size_t *out_len);
int if_ws_pmd_offer(unsigned char *out, size_t cap, size_t *out_len);
int if_ws_handshake_request_ex(const char *host, const char *path, const char *key, const char *subprotocol, const char *extensions, unsigned char *out, size_t cap, size_t *out_len);
int if_ws_extract_header(const char *headers, const char *name, unsigned char *out, size_t cap, size_t *out_len);
int if_ws_verify_accept(const char *key, const char *accept);

typedef struct { const char *hostname; const char *alpn; const unsigned char *ca_der; size_t ca_der_len; const unsigned char *ca_pem; size_t ca_pem_len; int64_t now_unix; int timeout_ms; uint32_t flags; } TlsOptions;
int if_tls_connect(const char *host, int port, const TlsOptions *opts, void **out, char *err, size_t errcap);
long if_tls_read(void *conn, unsigned char *buf, size_t cap);
long if_tls_write(void *conn, const unsigned char *buf, size_t len);
void if_tls_close(void *conn);
int if_tls_version(const void *conn);
bool if_tls_session_resumed(const void *conn);
int if_tls_ocsp_status(const void *conn);
int if_tls_set_ech_config(const char *hostname, const unsigned char *config_list, size_t config_list_len);
int if_ech_open_payload(const unsigned char *config_list, size_t config_list_len, const unsigned char *sk_r, const unsigned char *enc, const unsigned char *payload, size_t payload_len, const unsigned char *aad, size_t aad_len, unsigned char *out_inner, size_t cap, size_t *out_len);
const char *if_tls_alpn(const void *conn);
void if_tls_clear_session_cache(void);
int if_ech_config_info(const unsigned char *config_list, size_t len, unsigned char *out_public_name, size_t cap, unsigned char *out_config_id, uint16_t *out_aead_id);
int if_ech_seal_payload(const unsigned char *config_list, size_t len, const unsigned char *inner, size_t inner_len, const unsigned char *aad, size_t aad_len, unsigned char *out_enc, unsigned char *out_payload, size_t out_payload_cap, size_t *out_payload_len);
int if_ech_open_payload(const unsigned char *config_list, size_t len, const unsigned char *private_key, const unsigned char *enc, const unsigned char *payload, size_t payload_len, const unsigned char *aad, size_t aad_len, unsigned char *out, size_t out_cap, size_t *out_len);
int if_ocsp_verify(const unsigned char *ocsp, size_t ocsp_len, const unsigned char *leaf_der, size_t leaf_len, const unsigned char *issuer_der, size_t issuer_len, int64_t now_unix, int *out_status);

static size_t hex_decode(const char *hex, unsigned char *out) {
    size_t n = strlen(hex) / 2;
    for (size_t i = 0; i < n; i++) {
        unsigned int v = 0;
        sscanf(hex + i * 2, "%2x", &v);
        out[i] = (unsigned char)v;
    }
    return n;
}

static void test_crypto(void) {
    unsigned char digest[64];
    unsigned char expected[64];
    CHECK(if_sha1((const unsigned char *)"abc", 3, digest) == 0, "sha1 rc");
    hex_decode("a9993e364706816aba3e25717850c26c9cd0d89d", expected);
    CHECK(memcmp(digest, expected, 20) == 0, "sha1 abc vector");
    CHECK(if_md5((const unsigned char *)"abc", 3, digest) == 0, "md5 rc");
    hex_decode("900150983cd24fb0d6963f7d28e17f72", expected);
    CHECK(memcmp(digest, expected, 16) == 0, "md5 abc vector");
    unsigned char key[32], iv[16], plain[64], cipher[64], back[64];
    hex_decode("603deb1015ca71be2b73aef0857d77811f352c073b6108d72d9810a30914dff4", key);
    hex_decode("000102030405060708090a0b0c0d0e0f", iv);
    hex_decode("6bc1bee22e409f96e93d7e117393172aae2d8a571e03ac9c9eb76fac45af8e5130c81c46a35ce411e5fbc1191a0a52eff69f2445df4f9b17ad2b417be66c3710", plain);
    CHECK(if_aes_cbc_encrypt(key, 32, iv, plain, cipher, 64) == 0, "aes256 cbc encrypt rc");
    hex_decode("f58c4c04d6e5f1ba779eabfb5f7bfbd69cfc4e967edb808d679f777bc6702c7d39f23369a9d9bacfa530e26304231461b2eb05e2c39be9fcda6c19078c6a9d1b", expected);
    CHECK(memcmp(cipher, expected, 64) == 0, "aes256 cbc NIST vector");
    CHECK(if_aes_cbc_decrypt(key, 32, iv, cipher, back, 64) == 0, "aes256 cbc decrypt rc");
    CHECK(memcmp(back, plain, 64) == 0, "aes256 cbc roundtrip");
    unsigned char ikm[32], sk[32], pk[32];
    for (int i = 0; i < 32; i++) ikm[i] = (unsigned char)(i + 1);
    CHECK(if_hpke_derive_key_pair(ikm, 32, sk, pk) == 0, "hpke derive");
    for (int aead = 1; aead <= 3; aead += 2) {
        unsigned char enc[32], ct[128], opened[128];
        const char *msg = "hpke secret message";
        size_t msg_len = strlen(msg);
        CHECK(if_hpke_seal_base(aead, pk, (const unsigned char *)"info", 4, (const unsigned char *)"aad", 3, (const unsigned char *)msg, msg_len, enc, ct) == 0, "hpke seal");
        CHECK(if_hpke_open_base(aead, sk, enc, (const unsigned char *)"info", 4, (const unsigned char *)"aad", 3, ct, msg_len + 16, opened) == 0, "hpke open");
        CHECK(memcmp(opened, msg, msg_len) == 0, "hpke roundtrip");
        ct[0] ^= 1;
        CHECK(if_hpke_open_base(aead, sk, enc, (const unsigned char *)"info", 4, (const unsigned char *)"aad", 3, ct, msg_len + 16, opened) != 0, "hpke tamper rejected");
    }
    unsigned char config[256];
    size_t config_len = 0;
    unsigned char ech_sk[32], ech_pk[32];
    CHECK(if_hpke_derive_key_pair(ikm, 32, ech_sk, ech_pk) == 0, "ech key pair");
    unsigned char *p = config;
    size_t body_len = 1 + 2 + 2 + 32 + 2 + 4 + 1 + 1 + 11 + 2;
    *p++ = (unsigned char)((4 + body_len) >> 8);
    *p++ = (unsigned char)(4 + body_len);
    *p++ = 0xfe; *p++ = 0x0d;
    *p++ = (unsigned char)(body_len >> 8);
    *p++ = (unsigned char)body_len;
    *p++ = 7;
    *p++ = 0; *p++ = 0x20;
    *p++ = 0; *p++ = 32;
    memcpy(p, ech_pk, 32); p += 32;
    *p++ = 0; *p++ = 4;
    *p++ = 0; *p++ = 1; *p++ = 0; *p++ = 3;
    *p++ = 0;
    *p++ = 11;
    memcpy(p, "example.com", 11); p += 11;
    *p++ = 0; *p++ = 0;
    config_len = (size_t)(p - config);
    unsigned char public_name[256];
    unsigned char config_id = 0;
    uint16_t aead_id = 0;
    CHECK(if_ech_config_info(config, config_len, public_name, sizeof(public_name), &config_id, &aead_id) == 0, "ech config parse");
    CHECK(strcmp((const char *)public_name, "example.com") == 0 && config_id == 7 && aead_id == 3, "ech config fields");
    unsigned char enc[32], payload[256], opened[256];
    size_t payload_len = 0, opened_len = 0;
    const char *inner = "client-hello-inner-bytes";
    CHECK(if_ech_seal_payload(config, config_len, (const unsigned char *)inner, strlen(inner), (const unsigned char *)"outer", 5, enc, payload, sizeof(payload), &payload_len) == 0, "ech seal");
    CHECK(if_ech_open_payload(config, config_len, ech_sk, enc, payload, payload_len, (const unsigned char *)"outer", 5, opened, sizeof(opened), &opened_len) == 0, "ech open");
    CHECK(opened_len == strlen(inner) && memcmp(opened, inner, opened_len) == 0, "ech payload roundtrip");
}

static void test_websocket_pmd(void) {
    WsPmdParams params;
    CHECK(if_ws_pmd_parse("permessage-deflate; client_no_context_takeover; server_no_context_takeover", &params) == 0, "pmd parse");
    CHECK(params.enabled && params.client_no_context_takeover && params.server_no_context_takeover, "pmd params");
    CHECK(if_ws_pmd_parse("permessage-deflate; bogus=1", &params) != 0, "pmd bad param rejected");
    WsPmdParams takeover = { true, false, false, 15, 15 };
    void *state = if_ws_pmd_new(&takeover, true, 1 << 20);
    CHECK(state != NULL, "pmd new");
    unsigned char payload[128];
    size_t payload_len = hex_decode("f248cdc9c957c840903a0a05a945b9a9c5c589e9a9ba29a969398925a90ae5f94539298a0a1ee88a150100", payload);
    unsigned char *out = NULL;
    size_t out_len = 0;
    CHECK(if_ws_pmd_decompress(state, payload, payload_len, &out, &out_len) == 0, "pmd zlib payload decompress");
    CHECK(out_len == 63 && memcmp(out, "Hello hello hello, permessage-deflate world! Hello hello hello!", 63) == 0, "pmd zlib payload content");
    free(out);
    out = NULL;
    payload_len = hex_decode("c210d151284e4dcecf4b51801aa150945a5a9c5aac9091595c925f540935431100", payload);
    CHECK(if_ws_pmd_decompress(state, payload, payload_len, &out, &out_len) == 0, "pmd context takeover decompress");
    CHECK(out_len == 56 && memcmp(out, "Hello hello hello, second message reuses history! Hello!", 56) == 0, "pmd context takeover content");
    free(out);
    if_ws_pmd_destroy(state);
    void *sender = if_ws_pmd_new(&takeover, true, 1 << 20);
    void *receiver = if_ws_pmd_new(&takeover, false, 1 << 20);
    const char *msg = "compress me compress me compress me, websocket permessage deflate";
    unsigned char *compressed = NULL;
    size_t compressed_len = 0;
    CHECK(if_ws_pmd_compress(sender, (const unsigned char *)msg, strlen(msg), &compressed, &compressed_len) == 0, "pmd compress");
    unsigned char frame[512];
    size_t frame_len = 0;
    unsigned char mask[4] = { 1, 2, 3, 4 };
    CHECK(if_ws_frame_encode_rsv(1, true, 4, compressed, compressed_len, mask, frame, sizeof(frame), &frame_len) == 0, "ws rsv1 frame encode");
    WsFrame parsed;
    CHECK(if_ws_frame_parse_ex(frame, frame_len, &parsed, true) == 0 && parsed.rsv == 4, "ws rsv1 frame parse");
    unsigned char payload_out[512];
    size_t payload_out_len = 0, consumed = 0;
    CHECK(if_ws_frame_payload(frame, frame_len, &parsed, payload_out, sizeof(payload_out), &payload_out_len, &consumed) == 0, "ws frame payload");
    void *assembler = if_ws_assembler_new(1 << 20);
    CHECK(if_ws_assembler_set_pmd(assembler, &takeover, false) == 0, "assembler set pmd");
    unsigned char opcode = 0;
    const unsigned char *message = NULL;
    size_t message_len = 0;
    int feed_rc = if_ws_assembler_feed(assembler, &parsed, payload_out, payload_out_len, &opcode, &message, &message_len);
    CHECK(feed_rc == 1 && opcode == 1, "assembler pmd feed");
    CHECK(message_len == strlen(msg) && memcmp(message, msg, message_len) == 0, "assembler pmd message");
    if_ws_assembler_destroy(assembler);
    free(compressed);
    if_ws_pmd_destroy(sender);
    if_ws_pmd_destroy(receiver);
}

static void test_qpack_dynamic(void) {
    void *encoder = if_qpack_encoder_new(4096);
    void *decoder = if_qpack_decoder_new(4096);
    CHECK(encoder != NULL && decoder != NULL, "qpack state new");
    Net2Header headers[3] = {
        { ":method", "GET", false },
        { ":path", "/dynamic/path", false },
        { "x-custom-header", "custom-value", false },
    };
    unsigned char section[1024], stream[1024], ack[64];
    size_t section_len = 0, stream_len = 0, ack_len = 0;
    CHECK(if_qpack_encode_state(encoder, headers, 3, true, section, sizeof(section), &section_len, stream, sizeof(stream), &stream_len) == 0, "qpack encode state");
    CHECK(stream_len > 0, "qpack encoder stream produced");
    CHECK(if_qpack_decoder_on_encoder_data(decoder, stream, stream_len) == 0, "qpack decoder encoder stream");
    CHECK(if_qpack_decoder_insert_count(decoder) >= 2, "qpack dynamic inserts");
    Net2OwnedHeader *decoded = NULL;
    size_t decoded_count = 0;
    CHECK(if_qpack_decode_state(decoder, section, section_len, 0, &decoded, &decoded_count, ack, sizeof(ack), &ack_len) == 0, "qpack decode state");
    CHECK(decoded_count == 3, "qpack decoded count");
    if (decoded_count == 3) {
        CHECK(strcmp(decoded[1].name, ":path") == 0 && strcmp(decoded[1].value, "/dynamic/path") == 0, "qpack dynamic path");
        CHECK(strcmp(decoded[2].name, "x-custom-header") == 0 && strcmp(decoded[2].value, "custom-value") == 0, "qpack dynamic custom");
    }
    if_net2_headers_free(decoded, decoded_count);
    CHECK(ack_len > 0, "qpack section ack produced");
    CHECK(if_qpack_encoder_on_decoder_data(encoder, ack, ack_len) == 0, "qpack encoder ack");
    section_len = 0;
    stream_len = 0;
    CHECK(if_qpack_encode_state(encoder, headers, 3, true, section, sizeof(section), &section_len, stream, sizeof(stream), &stream_len) == 0, "qpack second encode");
    CHECK(if_qpack_decoder_on_encoder_data(decoder, stream, stream_len) == 0, "qpack second encoder stream");
    decoded = NULL;
    decoded_count = 0;
    ack_len = 0;
    CHECK(if_qpack_decode_state(decoder, section, section_len, 4, &decoded, &decoded_count, ack, sizeof(ack), &ack_len) == 0, "qpack second decode");
    CHECK(decoded_count == 3 && strcmp(decoded[2].value, "custom-value") == 0, "qpack second content");
    if_net2_headers_free(decoded, decoded_count);
    if_qpack_encoder_destroy(encoder);
    if_qpack_decoder_destroy(decoder);
}

static void test_quic(void) {
    unsigned char dcid[8];
    hex_decode("8394c8f03e515708", dcid);
    QuicKeys client_keys, server_keys;
    CHECK(if_quic_initial_keys(dcid, 8, &client_keys, &server_keys) == 0, "quic initial keys");
    unsigned char expected_key[16];
    hex_decode("1f369613dd76d5467730efcbe3b1a22d", expected_key);
    CHECK(client_keys.key_len == 16 && memcmp(client_keys.key, expected_key, 16) == 0, "quic rfc9001 client key");
    unsigned char expected_iv[12];
    hex_decode("fa044b2f42a3fd3b46fb255c", expected_iv);
    CHECK(memcmp(client_keys.iv, expected_iv, 12) == 0, "quic rfc9001 client iv");
    unsigned char expected_hp[16];
    hex_decode("9f50449e04a0e810283a1e9933adedd2", expected_hp);
    CHECK(client_keys.hp_key_len == 16 && memcmp(client_keys.hp_key, expected_hp, 16) == 0, "quic rfc9001 client hp");
    hex_decode("cf3a5331653c364c88f0f379b6067e37", expected_key);
    CHECK(server_keys.key_len == 16 && memcmp(server_keys.key, expected_key, 16) == 0, "quic rfc9001 server key");
    unsigned char header[64];
    size_t header_len = 0;
    header[header_len++] = 0xc0;
    header[header_len++] = 0; header[header_len++] = 0; header[header_len++] = 0; header[header_len++] = 1;
    header[header_len++] = 8;
    memcpy(header + header_len, dcid, 8); header_len += 8;
    header[header_len++] = 0;
    header[header_len++] = 0;
    size_t length_offset = header_len;
    header[header_len++] = 0x40;
    header[header_len++] = 0;
    size_t pn_offset = header_len;
    header[header_len++] = 0;
    const char *payload_text = "quic initial payload with crypto frame bytes";
    size_t payload_len = strlen(payload_text);
    header[length_offset] = (unsigned char)(0x40 | ((1 + payload_len + 16) >> 8));
    header[length_offset + 1] = (unsigned char)(1 + payload_len + 16);
    unsigned char packet[256];
    size_t packet_len = 0;
    CHECK(if_quic_packet_protect(&client_keys, header, header_len, pn_offset, 0, (const unsigned char *)payload_text, payload_len, packet, sizeof(packet), &packet_len) == 0, "quic protect");
    unsigned char opened[256];
    size_t opened_len = 0, opened_header_len = 0;
    uint64_t opened_pn = 99;
    CHECK(if_quic_packet_unprotect(&client_keys, packet, packet_len, pn_offset, 0, false, opened, sizeof(opened), &opened_len, &opened_pn, &opened_header_len) == 0, "quic unprotect");
    CHECK(opened_pn == 0 && opened_len == payload_len && memcmp(opened, payload_text, payload_len) == 0, "quic roundtrip");
    packet[packet_len - 1] ^= 1;
    CHECK(if_quic_packet_unprotect(&client_keys, packet, packet_len, pn_offset, 0, false, opened, sizeof(opened), &opened_len, &opened_pn, &opened_header_len) != 0, "quic tamper rejected");
    unsigned char secret[32];
    memset(secret, 0x42, sizeof(secret));
    QuicKeys chacha_keys;
    CHECK(if_quic_keys_from_secret(secret, 32, 2, &chacha_keys) == 0, "quic chacha keys");
    unsigned char short_header[16];
    short_header[0] = 0x40;
    memcpy(short_header + 1, dcid, 8);
    short_header[9] = 0;
    packet_len = 0;
    CHECK(if_quic_packet_protect(&chacha_keys, short_header, 10, 9, 7, (const unsigned char *)payload_text, payload_len, packet, sizeof(packet), &packet_len) == 0, "quic chacha protect");
    CHECK(if_quic_packet_unprotect(&chacha_keys, packet, packet_len, 9, 0, false, opened, sizeof(opened), &opened_len, &opened_pn, &opened_header_len) == 0, "quic chacha unprotect");
    CHECK(opened_pn == 7 && memcmp(opened, payload_text, payload_len) == 0, "quic chacha roundtrip");

    void *sender = if_quic_sender_new(1200);
    CHECK(sender != NULL, "quic sender new");
    for (uint64_t i = 0; i < 10; i++) {
        CHECK(if_quic_sender_on_sent(sender, i, 1200, true, true, 1000000 + i * 1000) == 0, "quic sender on_sent");
    }
    QuicSenderStats stats;
    CHECK(if_quic_sender_stats(sender, &stats) == 0, "quic sender stats");
    uint64_t cwnd_before = stats.cwnd;
    uint64_t acked = 0, lost = 0;
    uint64_t ranges[2] = { 9, 0 };
    CHECK(if_quic_sender_on_ack(sender, 9, 0, ranges, 1, 1100000, &acked, &lost) == 0, "quic sender ack");
    CHECK(acked == 10 && lost == 0, "quic ack counts");
    CHECK(if_quic_sender_stats(sender, &stats) == 0 && stats.cwnd > cwnd_before, "quic cwnd grows");
    CHECK(stats.smoothed_rtt_us > 0 && stats.pto_us > 0, "quic rtt and pto");
    for (uint64_t i = 10; i < 20; i++) {
        if_quic_sender_on_sent(sender, i, 1200, true, true, 1200000 + i * 1000);
    }
    uint64_t ack_one[2] = { 0, 0 };
    acked = 0; lost = 0;
    CHECK(if_quic_sender_on_ack(sender, 19, 0, ack_one, 1, 1300000, &acked, &lost) == 0, "quic sender ack with gap");
    CHECK(lost >= 3, "quic packet threshold loss");
    uint64_t cwnd_after_loss = 0;
    CHECK(if_quic_sender_stats(sender, &stats) == 0, "quic stats after loss");
    cwnd_after_loss = stats.cwnd;
    CHECK(cwnd_after_loss < cwnd_before + 10 * 1200, "quic cwnd reduced on loss");
    if_quic_sender_destroy(sender);

    void *tracker = if_quic_ack_tracker_new();
    CHECK(tracker != NULL, "quic ack tracker new");
    CHECK(if_quic_ack_tracker_on_packet(tracker, 5, true, 1000), "ack tracker packet");
    CHECK(if_quic_ack_tracker_on_packet(tracker, 7, true, 2000), "ack tracker packet 2");
    CHECK(if_quic_ack_tracker_should_ack(tracker, 2000, 25000), "ack tracker should ack");
    unsigned char ack_frame[64];
    size_t ack_frame_len = 0;
    CHECK(if_quic_ack_tracker_encode(tracker, 3000, 3, ack_frame, sizeof(ack_frame), &ack_frame_len) == 0 && ack_frame_len > 0, "ack tracker encode");
    if_quic_ack_tracker_destroy(tracker);

    void *stream = if_quic_recv_stream_new(1 << 20);
    CHECK(stream != NULL, "quic recv stream new");
    CHECK(if_quic_recv_stream_insert(stream, 5, (const unsigned char *)"world", 5, true) == 0, "quic stream insert tail");
    CHECK(if_quic_recv_stream_contiguous(stream) == 0, "quic stream gap");
    CHECK(if_quic_recv_stream_insert(stream, 0, (const unsigned char *)"hello", 5, false) == 0, "quic stream insert head");
    unsigned char stream_out[64];
    size_t stream_out_len = 0;
    bool fin = false;
    CHECK(if_quic_recv_stream_read(stream, stream_out, sizeof(stream_out), &stream_out_len, &fin) == 0, "quic stream read");
    CHECK(stream_out_len == 10 && memcmp(stream_out, "helloworld", 10) == 0 && fin, "quic stream content");
    if_quic_recv_stream_destroy(stream);
}

static int http_hits_cache = 0;
static int http_hits_etag = 0;
static int server_port = 0;
static volatile int server_stop = 0;

static void send_all_fd(int fd, const void *data, size_t len) {
    const unsigned char *p = data;
    while (len > 0) {
        ssize_t n = send(fd, p, len, 0);
        if (n <= 0) return;
        p += n;
        len -= (size_t)n;
    }
}

static void handle_http(int fd, const char *request) {
    if (strstr(request, "GET /gzip ") != NULL) {
        unsigned char body[64];
        size_t body_len = hex_decode("1f8b08000000000002034bafca2cd04dca4fa9d4cd48cdc9c90700a05509e60f000000", body);
        char head[256];
        int head_len = snprintf(head, sizeof(head), "HTTP/1.1 200 OK\r\nContent-Type: text/plain\r\nContent-Encoding: gzip\r\nContent-Length: %zu\r\nConnection: close\r\n\r\n", body_len);
        send_all_fd(fd, head, (size_t)head_len);
        send_all_fd(fd, body, body_len);
    } else if (strstr(request, "GET /double-gzip ") != NULL) {
        unsigned char inner[64];
        size_t inner_len = hex_decode("1f8b08000000000002034bafca2cd04dca4fa9d4cd48cdc9c90700a05509e60f000000", inner);
        (void)inner;
        (void)inner_len;
        const char *resp = "HTTP/1.1 200 OK\r\nContent-Encoding: gzip, gzip\r\nContent-Length: 0\r\nConnection: close\r\n\r\n";
        send_all_fd(fd, resp, strlen(resp));
    } else if (strstr(request, "GET /cache ") != NULL) {
        http_hits_cache++;
        const char *body = "cached-body";
        char head[256];
        int head_len = snprintf(head, sizeof(head), "HTTP/1.1 200 OK\r\nCache-Control: max-age=60\r\nContent-Length: %zu\r\nConnection: close\r\n\r\n", strlen(body));
        send_all_fd(fd, head, (size_t)head_len);
        send_all_fd(fd, body, strlen(body));
    } else if (strstr(request, "GET /etag ") != NULL) {
        http_hits_etag++;
        if (strstr(request, "If-None-Match: \"v1\"") != NULL) {
            const char *resp = "HTTP/1.1 304 Not Modified\r\nETag: \"v1\"\r\nCache-Control: max-age=60\r\nContent-Length: 0\r\nConnection: close\r\n\r\n";
            send_all_fd(fd, resp, strlen(resp));
        } else {
            const char *body = "etag-body";
            char head[256];
            int head_len = snprintf(head, sizeof(head), "HTTP/1.1 200 OK\r\nETag: \"v1\"\r\nCache-Control: max-age=0\r\nContent-Length: %zu\r\nConnection: close\r\n\r\n", strlen(body));
            send_all_fd(fd, head, (size_t)head_len);
            send_all_fd(fd, body, strlen(body));
        }
    } else {
        const char *body = "plain-body";
        char head[256];
        int head_len = snprintf(head, sizeof(head), "HTTP/1.1 200 OK\r\nContent-Length: %zu\r\nConnection: close\r\n\r\n", strlen(body));
        send_all_fd(fd, head, (size_t)head_len);
        send_all_fd(fd, body, strlen(body));
    }
}

static void handle_h2c(int fd, const unsigned char *initial, size_t initial_len) {
    unsigned char buf[65536];
    size_t len = initial_len;
    memcpy(buf, initial, initial_len);
    int sent_settings = 0;
    while (1) {
        size_t off = 0;
        if (len >= 24 && memcmp(buf, "PRI * HTTP/2.0\r\n\r\nSM\r\n\r\n", 24) == 0) off = 24;
        int got_headers = 0;
        while (len - off >= 9) {
            H2FrameView frame;
            size_t consumed = 0;
            if (if_h2_frame_parse(buf + off, len - off, &frame, &consumed) != 0) break;
            if (frame.frame_type == 1 && frame.stream_id == 1) got_headers = 1;
            off += consumed;
        }
        if (got_headers) break;
        ssize_t n = recv(fd, buf + len, sizeof(buf) - len, 0);
        if (n <= 0) return;
        len += (size_t)n;
    }
    unsigned char out[8192];
    size_t out_len = 0;
    if (!sent_settings) {
        unsigned char settings_payload[6] = { 0, 3, 0, 0, 0, 100 };
        if (if_h2_frame_encode(4, 0, 0, settings_payload, 6, out, sizeof(out), &out_len) == 0) send_all_fd(fd, out, out_len);
        sent_settings = 1;
    }
    void *encoder = if_hpack_encoder_new(4096);
    Net2Header headers[2] = { { ":status", "200", false }, { "content-type", "text/plain", false } };
    unsigned char block[1024];
    size_t block_len = 0;
    if_hpack_encode(encoder, headers, 2, true, block, sizeof(block), &block_len);
    if_hpack_encoder_destroy(encoder);
    size_t split = block_len / 2;
    if (split == 0) split = 1;
    out_len = 0;
    if_h2_frame_encode(1, 0, 1, block, split, out, sizeof(out), &out_len);
    send_all_fd(fd, out, out_len);
    out_len = 0;
    if_h2_frame_encode(9, 4, 1, block + split, block_len - split, out, sizeof(out), &out_len);
    send_all_fd(fd, out, out_len);
    const char *body = "hello h2 continuation";
    out_len = 0;
    if_h2_frame_encode(0, 1, 1, (const unsigned char *)body, strlen(body), out, sizeof(out), &out_len);
    send_all_fd(fd, out, out_len);
    struct timeval tv = { 0, 200000 };
    setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, sizeof(tv));
    unsigned char drain[4096];
    while (recv(fd, drain, sizeof(drain), 0) > 0) {}
}

static void *server_thread(void *arg) {
    (void)arg;
    int listener = socket(AF_INET, SOCK_STREAM, 0);
    int one = 1;
    setsockopt(listener, SOL_SOCKET, SO_REUSEADDR, &one, sizeof(one));
    struct sockaddr_in addr;
    memset(&addr, 0, sizeof(addr));
    addr.sin_family = AF_INET;
    addr.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
    addr.sin_port = 0;
    if (bind(listener, (struct sockaddr *)&addr, sizeof(addr)) != 0) return NULL;
    socklen_t addr_len = sizeof(addr);
    getsockname(listener, (struct sockaddr *)&addr, &addr_len);
    server_port = ntohs(addr.sin_port);
    listen(listener, 16);
    struct timeval tv = { 0, 200000 };
    setsockopt(listener, SOL_SOCKET, SO_RCVTIMEO, &tv, sizeof(tv));
    while (!server_stop) {
        int fd = accept(listener, NULL, NULL);
        if (fd < 0) continue;
        unsigned char buf[65536];
        ssize_t n = recv(fd, buf, sizeof(buf) - 1, 0);
        if (n > 0) {
            buf[n] = 0;
            if (n >= 24 && memcmp(buf, "PRI * HTTP/2.0\r\n\r\nSM\r\n\r\n", 24) == 0) {
                handle_h2c(fd, buf, (size_t)n);
            } else {
                while (strstr((const char *)buf, "\r\n\r\n") == NULL && n < (ssize_t)sizeof(buf) - 1) {
                    ssize_t more = recv(fd, buf + n, sizeof(buf) - 1 - (size_t)n, 0);
                    if (more <= 0) break;
                    n += more;
                    buf[n] = 0;
                }
                handle_http(fd, (const char *)buf);
            }
        }
        close(fd);
    }
    close(listener);
    return NULL;
}

static int fetch_url(const char *url, IllcaHttpResponse *resp) {
    char err[512] = {0};
    memset(resp, 0, sizeof(*resp));
    int rc = if_http_get(url, 5, resp, err, sizeof(err));
    if (rc != 0) fprintf(stderr, "fetch %s failed rc=%d err=%s\n", url, rc, err);
    return rc;
}

static void test_live_http(void) {
    pthread_t thread;
    pthread_create(&thread, NULL, server_thread, NULL);
    for (int i = 0; i < 100 && server_port == 0; i++) usleep(10000);
    CHECK(server_port != 0, "local server started");
    char url[256];
    IllcaHttpResponse resp;
    snprintf(url, sizeof(url), "http://127.0.0.1:%d/gzip", server_port);
    CHECK(fetch_url(url, &resp) == 0, "gzip fetch");
    CHECK(resp.status == 200 && resp.body.len == strlen("gzip-body-hello") && memcmp(resp.body.data, "gzip-body-hello", resp.body.len) == 0, "gzip auto decode");
    if_http_response_free(&resp);
    if_http_cache_clear();
    http_hits_cache = 0;
    snprintf(url, sizeof(url), "http://127.0.0.1:%d/cache", server_port);
    CHECK(fetch_url(url, &resp) == 0, "cache first fetch");
    CHECK(resp.body.len == strlen("cached-body"), "cache first body");
    if_http_response_free(&resp);
    CHECK(fetch_url(url, &resp) == 0, "cache second fetch");
    CHECK(resp.body.len == strlen("cached-body") && memcmp(resp.body.data, "cached-body", resp.body.len) == 0, "cache second body");
    if_http_response_free(&resp);
    CHECK(http_hits_cache == 1, "cache served without network");
    CHECK(if_http_cache_count() >= 1, "cache count");
    if_http_cache_clear();
    http_hits_etag = 0;
    snprintf(url, sizeof(url), "http://127.0.0.1:%d/etag", server_port);
    CHECK(fetch_url(url, &resp) == 0, "etag first fetch");
    if_http_response_free(&resp);
    CHECK(fetch_url(url, &resp) == 0, "etag revalidate fetch");
    CHECK(resp.status == 200 && resp.body.len == strlen("etag-body") && memcmp(resp.body.data, "etag-body", resp.body.len) == 0, "etag 304 served from cache");
    if_http_response_free(&resp);
    CHECK(http_hits_etag == 2, "etag revalidation hit network");
    if_http_cache_clear();
    setenv("IF_H2C", "1", 1);
    snprintf(url, sizeof(url), "http://127.0.0.1:%d/h2", server_port);
    CHECK(fetch_url(url, &resp) == 0, "h2c fetch");
    CHECK(resp.status == 200 && resp.body.len == strlen("hello h2 continuation") && memcmp(resp.body.data, "hello h2 continuation", resp.body.len) == 0, "h2c continuation body");
    const char *content_type = if_http_header(&resp, "content-type");
    CHECK(content_type != NULL && strcmp(content_type, "text/plain") == 0, "h2c header");
    if_http_response_free(&resp);
    unsetenv("IF_H2C");
    server_stop = 1;
    pthread_join(thread, NULL);
}

static unsigned char *read_file(const char *path, size_t *out_len) {
    FILE *f = fopen(path, "rb");
    if (!f) return NULL;
    fseek(f, 0, SEEK_END);
    long len = ftell(f);
    fseek(f, 0, SEEK_SET);
    unsigned char *data = malloc((size_t)len + 1);
    if (fread(data, 1, (size_t)len, f) != (size_t)len) {
        fclose(f);
        free(data);
        return NULL;
    }
    fclose(f);
    data[len] = 0;
    *out_len = (size_t)len;
    return data;
}

static int tls_roundtrip(const char *host, int port, const char *ca_path, const char *alpn, uint32_t flags, int *out_version, int *out_resumed, int *out_ocsp, char *out_alpn, size_t out_alpn_cap) {
    size_t ca_len = 0;
    unsigned char *ca = read_file(ca_path, &ca_len);
    if (!ca) return -100;
    TlsOptions opts;
    memset(&opts, 0, sizeof(opts));
    opts.hostname = host;
    opts.alpn = alpn;
    opts.ca_pem = ca;
    opts.ca_pem_len = ca_len;
    opts.timeout_ms = 10000;
    opts.flags = flags;
    void *conn = NULL;
    char err[512] = {0};
    int rc = if_tls_connect(host, port, &opts, &conn, err, sizeof(err));
    free(ca);
    if (rc != 0) {
        fprintf(stderr, "tls connect %s:%d flags=%u failed rc=%d err=%s\n", host, port, flags, rc, err);
        return rc;
    }
    if (out_version) *out_version = if_tls_version(conn);
    if (out_resumed) *out_resumed = if_tls_session_resumed(conn) ? 1 : 0;
    if (out_ocsp) *out_ocsp = if_tls_ocsp_status(conn);
    if (out_alpn && out_alpn_cap > 0) {
        const char *selected = if_tls_alpn(conn);
        snprintf(out_alpn, out_alpn_cap, "%s", selected ? selected : "");
    }
    const char *request = "GET / HTTP/1.1\r\nHost: localhost\r\nConnection: close\r\n\r\n";
    if (strstr(alpn, "h2") != NULL) {
        unsigned char preface[64];
        memcpy(preface, "PRI * HTTP/2.0\r\n\r\nSM\r\n\r\n", 24);
        unsigned char settings[9] = {0, 0, 0, 4, 0, 0, 0, 0, 0};
        memcpy(preface + 24, settings, 9);
        if_tls_write(conn, preface, 33);
    } else {
        if_tls_write(conn, (const unsigned char *)request, strlen(request));
    }
    unsigned char buf[16384];
    size_t total = 0;
    while (total < sizeof(buf) - 1) {
        long n = if_tls_read(conn, buf + total, sizeof(buf) - 1 - total);
        if (n <= 0) break;
        total += (size_t)n;
        if (total > 0 && strstr((const char *)buf, "tls-body") != NULL) break;
        if (strstr(alpn, "h2") != NULL && total >= 9) break;
    }
    buf[total] = 0;
    int ok = 0;
    if (strstr(alpn, "h2") != NULL) {
        ok = total >= 9;
    } else {
        ok = total > 0;
    }
    if_tls_close(conn);
    return ok ? 0 : -101;
}

static int ws_echo(int port) {
    int fd = socket(AF_INET, SOCK_STREAM, 0);
    if (fd < 0) return 1;
    struct sockaddr_in addr;
    memset(&addr, 0, sizeof(addr));
    addr.sin_family = AF_INET;
    addr.sin_port = htons((uint16_t)port);
    addr.sin_addr.s_addr = htonl(0x7f000001);
    if (connect(fd, (struct sockaddr *)&addr, sizeof(addr)) != 0) { close(fd); return 1; }
    unsigned char offer[256];
    size_t offer_len = 0;
    if (if_ws_pmd_offer(offer, sizeof(offer) - 1, &offer_len) != 0) { close(fd); return 1; }
    offer[offer_len] = 0;
    const char *key = "dGhlIHNhbXBsZSBub25jZQ==";
    unsigned char request[2048];
    size_t request_len = 0;
    char host[64];
    snprintf(host, sizeof(host), "127.0.0.1:%d", port);
    if (if_ws_handshake_request_ex(host, "/echo", key, NULL, (const char *)offer, request, sizeof(request), &request_len) != 0) { close(fd); return 1; }
    if (send(fd, request, request_len, 0) != (ssize_t)request_len) { close(fd); return 1; }
    unsigned char buf[8192];
    size_t total = 0;
    size_t header_end = 0;
    while (total < sizeof(buf) - 1) {
        ssize_t n = recv(fd, buf + total, sizeof(buf) - 1 - total, 0);
        if (n <= 0) { close(fd); return 1; }
        total += (size_t)n;
        buf[total] = 0;
        char *end = strstr((const char *)buf, "\r\n\r\n");
        if (end) { header_end = (size_t)(end - (const char *)buf) + 4; break; }
    }
    if (!header_end || strstr((const char *)buf, "101") == NULL) { close(fd); return 1; }
    unsigned char accept[128];
    size_t accept_len = 0;
    if (if_ws_extract_header((const char *)buf, "Sec-WebSocket-Accept", accept, sizeof(accept) - 1, &accept_len) != 0) { close(fd); return 1; }
    accept[accept_len] = 0;
    if (if_ws_verify_accept(key, (const char *)accept) != 0) { close(fd); return 1; }
    unsigned char extensions[256];
    size_t extensions_len = 0;
    if (if_ws_extract_header((const char *)buf, "Sec-WebSocket-Extensions", extensions, sizeof(extensions) - 1, &extensions_len) != 0) { close(fd); return 1; }
    extensions[extensions_len] = 0;
    WsPmdParams params;
    if (if_ws_pmd_parse((const char *)extensions, &params) != 0 || !params.enabled) { close(fd); return 1; }
    printf("ws negotiated %s\n", extensions);
    void *sender = if_ws_pmd_new(&params, true, 1 << 20);
    void *assembler = if_ws_assembler_new(1 << 20);
    if (!sender || !assembler || if_ws_assembler_set_pmd(assembler, &params, true) != 0) { close(fd); return 1; }
    size_t pending = total - header_end;
    memmove(buf, buf + header_end, pending);
    total = pending;
    const char *messages[2] = { "hello websocket permessage-deflate hello websocket", "second message second message second" };
    for (int i = 0; i < 2; i++) {
        unsigned char *compressed = NULL;
        size_t compressed_len = 0;
        if (if_ws_pmd_compress(sender, (const unsigned char *)messages[i], strlen(messages[i]), &compressed, &compressed_len) != 0) { close(fd); return 1; }
        unsigned char frame[4096];
        size_t frame_len = 0;
        unsigned char mask[4] = { 1, 2, 3, 4 };
        int rc = if_ws_frame_encode_rsv(1, true, 4, compressed, compressed_len, mask, frame, sizeof(frame), &frame_len);
        free(compressed);
        if (rc != 0 || send(fd, frame, frame_len, 0) != (ssize_t)frame_len) { close(fd); return 1; }
        int done = 0;
        while (!done) {
            WsFrame parsed;
            if (total >= 2 && if_ws_frame_parse_ex(buf, total, &parsed, true) == 0) {
                unsigned char payload[8192];
                size_t payload_len = 0;
                size_t consumed = 0;
                if (if_ws_frame_payload(buf, total, &parsed, payload, sizeof(payload), &payload_len, &consumed) == 0) {
                    unsigned char opcode = 0;
                    const unsigned char *message = NULL;
                    size_t message_len = 0;
                    int feed = if_ws_assembler_feed(assembler, &parsed, payload, payload_len, &opcode, &message, &message_len);
                    memmove(buf, buf + consumed, total - consumed);
                    total -= consumed;
                    if (feed == 1) {
                        printf("ws echo %.*s\n", (int)message_len, message);
                        if (opcode != 1 || message_len != strlen(messages[i]) || memcmp(message, messages[i], message_len) != 0) { close(fd); return 1; }
                        done = 1;
                        break;
                    }
                    if (feed < 0) { close(fd); return 1; }
                    continue;
                }
            }
            ssize_t n = recv(fd, buf + total, sizeof(buf) - total, 0);
            if (n <= 0) { close(fd); return 1; }
            total += (size_t)n;
        }
    }
    if_ws_pmd_destroy(sender);
    if_ws_assembler_destroy(assembler);
    close(fd);
    return 0;
}

int main(int argc, char **argv) {
    unsetenv("http_proxy");
    unsetenv("https_proxy");
    unsetenv("HTTP_PROXY");
    unsetenv("HTTPS_PROXY");
    unsetenv("all_proxy");
    unsetenv("ALL_PROXY");
    setenv("no_proxy", "127.0.0.1,localhost", 1);
    setenv("NO_PROXY", "127.0.0.1,localhost", 1);
    if (argc >= 2 && strcmp(argv[1], "tls") == 0) {
        if (argc < 6) return 2;
        const char *host = argv[2];
        int port = atoi(argv[3]);
        const char *ca_path = argv[4];
        const char *alpn = argv[5];
        uint32_t flags = argc >= 7 ? (uint32_t)strtoul(argv[6], NULL, 0) : 0;
        int repeat = argc >= 8 ? atoi(argv[7]) : 1;
        int version = 0, resumed = 0, ocsp = -1;
        char selected[128] = {0};
        if_tls_clear_session_cache();
        for (int i = 0; i < repeat; i++) {
            int rc = tls_roundtrip(host, port, ca_path, alpn, flags, &version, &resumed, &ocsp, selected, sizeof(selected));
            printf("tls attempt=%d rc=%d version=0x%04x resumed=%d ocsp=%d alpn=%s\n", i, rc, version, resumed, ocsp, selected);
            if (rc != 0) return 1;
            usleep(100000);
        }
        return 0;
    }
    if (argc >= 2 && strcmp(argv[1], "https-get") == 0) {
        if (argc < 4) return 2;
        if (if_http_set_ca_file(argv[3]) != 0) return 2;
        if_http_cache_clear();
        IllcaHttpResponse resp;
        int rc = fetch_url(argv[2], &resp);
        if (rc != 0) return 1;
        printf("https status=%d body=%.*s\n", resp.status, (int)resp.body.len, resp.body.data ? resp.body.data : "");
        int ok = resp.status == 200 && resp.body.len > 0;
        if_http_response_free(&resp);
        return ok ? 0 : 1;
    }
    if (argc >= 6 && strcmp(argv[1], "ech-connect") == 0) {
        size_t config_len = 0;
        unsigned char *config = read_file(argv[4], &config_len);
        if (!config) return 2;
        int rc = if_tls_set_ech_config(argv[5], config, config_len);
        if (rc != 0) { printf("ech set config rc=%d\n", rc); return 1; }
        int version = 0, resumed = 0, ocsp = -1;
        char alpn[64] = {0};
        rc = tls_roundtrip(argv[5], atoi(argv[2]), argv[3], "http/1.1", 0, &version, &resumed, &ocsp, alpn, sizeof(alpn));
        printf("ech connect rc=%d version=0x%04x alpn=%s\n", rc, version, alpn);
        return rc == 0 ? 0 : 1;
    }
    if (argc >= 3 && strcmp(argv[1], "ws-echo") == 0) {
        return ws_echo(atoi(argv[2]));
    }
    if (argc >= 2 && strcmp(argv[1], "ocsp-verify") == 0) {
        if (argc < 5) return 2;
        size_t ocsp_len = 0, leaf_len = 0, issuer_len = 0;
        unsigned char *ocsp = read_file(argv[2], &ocsp_len);
        unsigned char *leaf = read_file(argv[3], &leaf_len);
        unsigned char *issuer = read_file(argv[4], &issuer_len);
        if (!ocsp || !leaf || !issuer) return 2;
        int status = -1;
        int rc = if_ocsp_verify(ocsp, ocsp_len, leaf, leaf_len, issuer, issuer_len, 0, &status);
        printf("ocsp rc=%d status=%d\n", rc, status);
        return rc == 0 && status == 0 ? 0 : 1;
    }
    test_crypto();
    test_websocket_pmd();
    test_qpack_dynamic();
    test_quic();
    test_live_http();
    printf("test_net_live: %d checks, %d failures\n", checks, failures);
    return failures == 0 ? 0 : 1;
}
