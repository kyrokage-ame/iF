#include "illca.h"
#include "if_net2.h"
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
static int checks = 0;
static int failures = 0;
#define CHECK(cond) do { checks++; if (!(cond)) { failures++; printf("FAIL %s:%d: %s\n", __FILE__, __LINE__, #cond); } } while (0)
static int hexval(char ch) {
    if (ch >= '0' && ch <= '9') return ch - '0';
    if (ch >= 'a' && ch <= 'f') return ch - 'a' + 10;
    if (ch >= 'A' && ch <= 'F') return ch - 'A' + 10;
    return -1;
}
static size_t unhex(const char *hex, uint8_t *out) {
    size_t n = strlen(hex) / 2;
    for (size_t i = 0; i < n; i++) out[i] = (uint8_t)(hexval(hex[i * 2]) * 16 + hexval(hex[i * 2 + 1]));
    return n;
}
static void check_bytes(const uint8_t *actual, size_t actual_len, const char *expected_hex) {
    uint8_t expected[4096];
    size_t expected_len = unhex(expected_hex, expected);
    checks++;
    if (actual_len != expected_len || memcmp(actual, expected, expected_len) != 0) {
        failures++;
        printf("FAIL bytes len %zu want %zu got", actual_len, expected_len);
        for (size_t i = 0; i < actual_len && i < 64; i++) printf(" %02x", actual[i]);
        printf(" want %s\n", expected_hex);
    }
}
static void check_header(const IllcaNet2OwnedHeader *h, const char *name, const char *value) {
    checks += 2;
    if (!h->name || strcmp(h->name, name) != 0) { failures++; printf("FAIL header name got %s want %s\n", h->name ? h->name : "(null)", name); }
    if (!h->value || strcmp(h->value, value) != 0) { failures++; printf("FAIL header value got %s want %s\n", h->value ? h->value : "(null)", value); }
}
static void test_h2_frames(void) {
    uint8_t buf[1024];
    size_t len = 0;
    CHECK(if_h2_client_preface(buf, sizeof(buf), &len) == 0);
    CHECK(len == 24);
    CHECK(if_h2_is_client_preface(buf, len));
    CHECK(!if_h2_is_client_preface((const uint8_t *)"GET / HTTP/1.1\r\n\r\n", 18));
    uint16_t ids[] = {3, 4, 5};
    uint32_t values[] = {100, 65535, 16384};
    CHECK(if_h2_settings_encode(ids, values, 3, false, buf, sizeof(buf), &len) == 0);
    IllcaH2Frame frame;
    size_t consumed = 0;
    CHECK(if_h2_frame_parse(buf, len, &frame, &consumed) == 0);
    CHECK(frame.type == 4 && frame.stream_id == 0 && frame.length == 18 && consumed == len);
    uint16_t ids_out[8];
    uint32_t values_out[8];
    size_t count = 0;
    CHECK(if_h2_settings_parse(frame.payload, frame.length, frame.flags, ids_out, values_out, 8, &count) == 0);
    CHECK(count == 3 && ids_out[0] == 3 && values_out[0] == 100 && ids_out[2] == 5 && values_out[2] == 16384);
    CHECK(if_h2_settings_encode(ids, values, 1, true, buf, sizeof(buf), &len) != 0);
    uint16_t bad_id[] = {2};
    uint32_t bad_value[] = {2};
    CHECK(if_h2_settings_encode(bad_id, bad_value, 1, false, buf, sizeof(buf), &len) != 0);
    uint32_t bad_frame_size[] = {100};
    uint16_t frame_size_id[] = {5};
    CHECK(if_h2_settings_encode(frame_size_id, bad_frame_size, 1, false, buf, sizeof(buf), &len) != 0);
    CHECK(if_h2_settings_encode(NULL, NULL, 0, true, buf, sizeof(buf), &len) == 0);
    CHECK(if_h2_frame_parse(buf, len, &frame, &consumed) == 0 && frame.flags == 1 && frame.length == 0);
    CHECK(if_h2_settings_parse(frame.payload, frame.length, frame.flags, ids_out, values_out, 8, &count) == 0 && count == 0);
    CHECK(if_h2_frame_parse(buf, 5, &frame, &consumed) == IF_NET2_NEED_MORE);
    const uint8_t opaque[8] = {1, 2, 3, 4, 5, 6, 7, 8};
    CHECK(if_h2_ping_encode(opaque, false, buf, sizeof(buf), &len) == 0);
    CHECK(if_h2_frame_parse(buf, len, &frame, &consumed) == 0 && frame.type == 6);
    uint8_t opaque_out[8];
    CHECK(if_h2_ping_parse(frame.payload, frame.length, opaque_out) == 0);
    CHECK(memcmp(opaque, opaque_out, 8) == 0);
    CHECK(if_h2_ping_parse(frame.payload, 7, opaque_out) != 0);
    CHECK(if_h2_goaway_encode(7, 2, (const uint8_t *)"bye", 3, buf, sizeof(buf), &len) == 0);
    CHECK(if_h2_frame_parse(buf, len, &frame, &consumed) == 0 && frame.type == 7);
    uint32_t last = 0, error = 0;
    const uint8_t *debug = NULL;
    size_t debug_len = 0;
    CHECK(if_h2_goaway_parse(frame.payload, frame.length, &last, &error, &debug, &debug_len) == 0);
    CHECK(last == 7 && error == 2 && debug_len == 3 && memcmp(debug, "bye", 3) == 0);
    CHECK(if_h2_rst_stream_encode(3, 8, buf, sizeof(buf), &len) == 0);
    CHECK(if_h2_frame_parse(buf, len, &frame, &consumed) == 0 && frame.stream_id == 3);
    CHECK(if_h2_rst_stream_parse(frame.payload, frame.length, &error) == 0 && error == 8);
    CHECK(if_h2_rst_stream_encode(0, 8, buf, sizeof(buf), &len) != 0);
    CHECK(if_h2_window_update_encode(0, 1000, buf, sizeof(buf), &len) == 0);
    CHECK(if_h2_frame_parse(buf, len, &frame, &consumed) == 0 && frame.type == 8);
    uint32_t increment = 0;
    CHECK(if_h2_window_update_parse(frame.payload, frame.length, &increment) == 0 && increment == 1000);
    CHECK(if_h2_window_update_encode(0, 0, buf, sizeof(buf), &len) != 0);
    CHECK(if_h2_priority_encode(3, 1, 200, true, buf, sizeof(buf), &len) == 0);
    CHECK(if_h2_frame_parse(buf, len, &frame, &consumed) == 0 && frame.type == 2);
    uint32_t dependency = 0;
    uint8_t weight = 0;
    bool exclusive = false;
    CHECK(if_h2_priority_parse(frame.payload, frame.length, &dependency, &weight, &exclusive) == 0);
    CHECK(dependency == 1 && weight == 200 && exclusive);
    CHECK(if_h2_priority_share(15, 32) == 0.5);
    uint8_t headers_payload[] = {3, 0x80, 0, 0, 1, 15, 0x82, 0x86, 0, 0, 0};
    const uint8_t *block = NULL;
    size_t block_len = 0;
    CHECK(if_h2_headers_block(headers_payload, sizeof(headers_payload), 0x28, &block, &block_len, &dependency, &weight, &exclusive) == 0);
    CHECK(block_len == 2 && block[0] == 0x82 && dependency == 1 && weight == 15 && exclusive);
    uint8_t data_payload[] = {2, 'h', 'i', 0, 0};
    const uint8_t *data = NULL;
    size_t data_len = 0;
    CHECK(if_h2_data_payload(data_payload, sizeof(data_payload), 0x08, &data, &data_len) == 0);
    CHECK(data_len == 2 && memcmp(data, "hi", 2) == 0);
    uint8_t bad_pad[] = {9, 'x'};
    CHECK(if_h2_data_payload(bad_pad, sizeof(bad_pad), 0x08, &data, &data_len) != 0);
}
static void test_hpack_rfc(bool huffman) {
    IllcaHpackEncoder *enc = if_hpack_encoder_new(4096);
    IllcaHpackDecoder *dec = if_hpack_decoder_new(4096);
    CHECK(enc != NULL && dec != NULL);
    uint8_t buf[4096];
    size_t len = 0;
    IllcaNet2Header req1[] = {{":method", "GET", false}, {":scheme", "http", false}, {":path", "/", false}, {":authority", "www.example.com", false}};
    CHECK(if_hpack_encode(enc, req1, 4, huffman, buf, sizeof(buf), &len) == 0);
    check_bytes(buf, len, huffman ? "828684418cf1e3c2e5f23a6ba0ab90f4ff" : "828684410f7777772e6578616d706c652e636f6d");
    CHECK(if_hpack_encoder_dynamic_count(enc) == 1);
    CHECK(if_hpack_encoder_dynamic_size(enc) == 57);
    IllcaNet2OwnedHeader *out = NULL;
    size_t count = 0;
    CHECK(if_hpack_decode(dec, buf, len, &out, &count) == 0);
    CHECK(count == 4);
    if (count == 4) {
        check_header(&out[0], ":method", "GET");
        check_header(&out[3], ":authority", "www.example.com");
    }
    if_net2_headers_free(out, count);
    IllcaNet2Header req2[] = {{":method", "GET", false}, {":scheme", "http", false}, {":path", "/", false}, {":authority", "www.example.com", false}, {"cache-control", "no-cache", false}};
    CHECK(if_hpack_encode(enc, req2, 5, huffman, buf, sizeof(buf), &len) == 0);
    check_bytes(buf, len, huffman ? "828684be5886a8eb10649cbf" : "828684be58086e6f2d6361636865");
    CHECK(if_hpack_encoder_dynamic_size(enc) == 110);
    CHECK(if_hpack_decode(dec, buf, len, &out, &count) == 0 && count == 5);
    if (count == 5) check_header(&out[4], "cache-control", "no-cache");
    if_net2_headers_free(out, count);
    IllcaNet2Header req3[] = {{":method", "GET", false}, {":scheme", "https", false}, {":path", "/index.html", false}, {":authority", "www.example.com", false}, {"custom-key", "custom-value", false}};
    CHECK(if_hpack_encode(enc, req3, 5, huffman, buf, sizeof(buf), &len) == 0);
    check_bytes(buf, len, huffman ? "828785bf408825a849e95ba97d7f8925a849e95bb8e8b4bf" : "828785bf400a637573746f6d2d6b65790c637573746f6d2d76616c7565");
    CHECK(if_hpack_encoder_dynamic_size(enc) == 164);
    CHECK(if_hpack_decoder_dynamic_size(dec) == 110);
    CHECK(if_hpack_decode(dec, buf, len, &out, &count) == 0 && count == 5);
    if (count == 5) {
        check_header(&out[1], ":scheme", "https");
        check_header(&out[4], "custom-key", "custom-value");
    }
    CHECK(if_hpack_decoder_dynamic_size(dec) == 164);
    if_net2_headers_free(out, count);
    if_hpack_encoder_destroy(enc);
    if_hpack_decoder_destroy(dec);
}
static void test_hpack_more(void) {
    uint8_t buf[4096];
    size_t len = 0;
    uint64_t value = 0;
    size_t consumed = 0;
    CHECK(if_hpack_encode_integer(10, 5, 0, buf, sizeof(buf), &len) == 0);
    check_bytes(buf, len, "0a");
    CHECK(if_hpack_encode_integer(1337, 5, 0, buf, sizeof(buf), &len) == 0);
    check_bytes(buf, len, "1f9a0a");
    CHECK(if_hpack_decode_integer(buf, len, 5, &value, &consumed) == 0 && value == 1337 && consumed == 3);
    CHECK(if_hpack_encode_integer(42, 8, 0, buf, sizeof(buf), &len) == 0);
    check_bytes(buf, len, "2a");
    const char *name = NULL;
    const char *val = NULL;
    CHECK(if_hpack_static_entry(2, &name, &val) == 0 && strcmp(name, ":method") == 0 && strcmp(val, "GET") == 0);
    CHECK(if_hpack_static_entry(61, &name, &val) == 0 && strcmp(name, "www-authenticate") == 0);
    CHECK(if_hpack_static_entry(62, &name, &val) != 0);
    CHECK(if_hpack_static_entry(0, &name, &val) != 0);
    CHECK(if_hpack_huffman_encode((const uint8_t *)"www.example.com", 15, buf, sizeof(buf), &len) == 0);
    check_bytes(buf, len, "f1e3c2e5f23a6ba0ab90f4ff");
    uint8_t decoded[4096];
    size_t decoded_len = 0;
    CHECK(if_hpack_huffman_decode(buf, len, decoded, sizeof(decoded), &decoded_len) == 0);
    CHECK(decoded_len == 15 && memcmp(decoded, "www.example.com", 15) == 0);
    uint8_t all_bytes[256];
    for (int i = 0; i < 256; i++) all_bytes[i] = (uint8_t)i;
    CHECK(if_hpack_huffman_encode(all_bytes, 256, buf, sizeof(buf), &len) == 0);
    CHECK(if_hpack_huffman_decode(buf, len, decoded, sizeof(decoded), &decoded_len) == 0);
    CHECK(decoded_len == 256 && memcmp(decoded, all_bytes, 256) == 0);
    uint8_t eos[] = {0xff, 0xff, 0xff, 0xff};
    CHECK(if_hpack_huffman_decode(eos, sizeof(eos), decoded, sizeof(decoded), &decoded_len) != 0);
    uint8_t bad_pad[] = {0x00};
    CHECK(if_hpack_huffman_decode(bad_pad, sizeof(bad_pad), decoded, sizeof(decoded), &decoded_len) != 0);
    CHECK(if_hpack_string_encode((const uint8_t *)"hello", 5, false, buf, sizeof(buf), &len) == 0);
    CHECK(if_hpack_string_decode(buf, len, decoded, sizeof(decoded), &decoded_len, &consumed) == 0);
    CHECK(decoded_len == 5 && consumed == len && memcmp(decoded, "hello", 5) == 0);
    IllcaHpackEncoder *enc = if_hpack_encoder_new(64);
    IllcaHpackDecoder *dec = if_hpack_decoder_new(4096);
    CHECK(enc != NULL && dec != NULL);
    CHECK(if_hpack_encoder_set_table_size(enc, 32, buf, sizeof(buf), &len) == 0);
    check_bytes(buf, len, "3f01");
    IllcaNet2OwnedHeader *out = NULL;
    size_t count = 0;
    CHECK(if_hpack_decode(dec, buf, len, &out, &count) == 0 && count == 0);
    if_net2_headers_free(out, count);
    IllcaNet2Header headers[] = {{"x-a", "1", false}, {"x-b", "22222222222222222222", false}, {"authorization", "Bearer secret", true}};
    CHECK(if_hpack_encode(enc, headers, 3, false, buf, sizeof(buf), &len) == 0);
    CHECK(if_hpack_encoder_dynamic_size(enc) <= 32);
    CHECK(if_hpack_decode(dec, buf, len, &out, &count) == 0 && count == 3);
    if (count == 3) check_header(&out[2], "authorization", "Bearer secret");
    if_net2_headers_free(out, count);
    IllcaNet2Header bad[] = {{"X-Upper", "1", false}};
    CHECK(if_hpack_encode(enc, bad, 1, false, buf, sizeof(buf), &len) != 0);
    uint8_t bad_index[] = {0xff, 0x01};
    CHECK(if_hpack_decode(dec, bad_index, sizeof(bad_index), &out, &count) != 0);
    uint8_t zero_index[] = {0x80};
    CHECK(if_hpack_decode(dec, zero_index, sizeof(zero_index), &out, &count) != 0);
    if_hpack_encoder_destroy(enc);
    if_hpack_decoder_destroy(dec);
    IllcaHpackEncoder *enc2 = if_hpack_encoder_new(4096);
    IllcaNet2Header small_headers[] = {{":authority", "www.example.com", false}};
    uint8_t tiny[4];
    CHECK(if_hpack_encode(enc2, small_headers, 1, false, tiny, sizeof(tiny), &len) != 0);
    CHECK(len == 17);
    CHECK(if_hpack_encoder_dynamic_count(enc2) == 0);
    CHECK(if_hpack_encode(enc2, small_headers, 1, false, buf, sizeof(buf), &len) == 0);
    check_bytes(buf, len, "410f7777772e6578616d706c652e636f6d");
    CHECK(if_hpack_encoder_dynamic_count(enc2) == 1);
    if_hpack_encoder_destroy(enc2);
    IllcaHpackDecoder *dec2 = if_hpack_decoder_new(4096);
    uint8_t response[512];
    size_t response_len = unhex("4803333032580770726976617465611d4d6f6e2c203231204f637420323031332032303a31333a323120474d546e1768747470733a2f2f7777772e6578616d706c652e636f6d", response);
    CHECK(if_hpack_decode(dec2, response, response_len, &out, &count) == 0 && count == 4);
    if (count == 4) {
        check_header(&out[0], ":status", "302");
        check_header(&out[2], "date", "Mon, 21 Oct 2013 20:13:21 GMT");
        check_header(&out[3], "location", "https://www.example.com");
    }
    if_net2_headers_free(out, count);
    if_hpack_decoder_destroy(dec2);
}
static void test_h2_stream(void) {
    IllcaH2Flow flow;
    if_h2_flow_init(&flow, 65535);
    IllcaH2Stream stream;
    if_h2_stream_init(&stream, 3, &flow);
    CHECK(stream.state == IF_H2_STREAM_IDLE && stream.send_window == 65535);
    CHECK(if_h2_stream_send_data(&stream, &flow, 1, false) != 0);
    CHECK(if_h2_stream_send_headers(&stream, false) == 0 && stream.state == IF_H2_STREAM_OPEN);
    CHECK(if_h2_stream_send_data(&stream, &flow, 100, false) == 0);
    CHECK(stream.send_window == 65435 && flow.send_window == 65435);
    CHECK(if_h2_stream_send_data(&stream, &flow, 70000, false) != 0);
    CHECK(if_h2_stream_window_update(&stream, 1000) == 0 && stream.send_window == 66435);
    CHECK(if_h2_stream_window_update(&stream, 0) != 0);
    CHECK(if_h2_flow_window_update(&flow, 1000) == 0 && flow.send_window == 66435);
    CHECK(if_h2_stream_recv_headers(&stream, false) == 0);
    CHECK(if_h2_stream_recv_data(&stream, &flow, 35, true) == 0);
    CHECK(stream.state == IF_H2_STREAM_HALF_CLOSED_REMOTE && stream.recv_window == 65500);
    CHECK(if_h2_stream_send_data(&stream, &flow, 10, true) == 0);
    CHECK(stream.state == IF_H2_STREAM_CLOSED);
    CHECK(if_h2_stream_recv_rst(&stream) != 0);
    IllcaH2Stream streams[2];
    if_h2_stream_init(&streams[0], 5, &flow);
    if_h2_stream_init(&streams[1], 7, &flow);
    CHECK(if_h2_stream_send_headers(&streams[0], false) == 0);
    CHECK(if_h2_flow_set_initial_send_window(&flow, streams, 2, 70000) == 0);
    CHECK(streams[0].send_window == 70000 && streams[1].send_window == 65535);
    CHECK(if_h2_flow_set_initial_send_window(&flow, streams, 2, -1) != 0);
    CHECK(if_h2_stream_send_rst(&streams[0]) == 0 && streams[0].state == IF_H2_STREAM_CLOSED);
}
static void test_websocket(void) {
    uint8_t digest[20];
    CHECK(if_ws_sha1((const uint8_t *)"abc", 3, digest) == 0);
    check_bytes(digest, 20, "a9993e364706816aba3e25717850c26c9cd0d89d");
    CHECK(if_ws_sha1((const uint8_t *)"", 0, digest) == 0);
    check_bytes(digest, 20, "da39a3ee5e6b4b0d3255bfef95601890afd80709");
    char text[1024];
    size_t len = 0;
    CHECK(if_ws_base64_encode((const uint8_t *)"foobar", 6, text, sizeof(text), &len) == 0);
    CHECK(strcmp(text, "Zm9vYmFy") == 0 && len == 8);
    uint8_t decoded[64];
    size_t decoded_len = 0;
    CHECK(if_ws_base64_decode("Zm9vYg==", 8, decoded, sizeof(decoded), &decoded_len) == 0);
    CHECK(decoded_len == 4 && memcmp(decoded, "foob", 4) == 0);
    CHECK(if_ws_base64_decode("Zm9vYg", 6, decoded, sizeof(decoded), &decoded_len) != 0);
    CHECK(if_ws_base64_decode("Zm9*", 4, decoded, sizeof(decoded), &decoded_len) != 0);
    const uint8_t nonce[16] = {0x01, 0x02, 0x03, 0x04, 0x05, 0x06, 0x07, 0x08, 0x09, 0x0a, 0x0b, 0x0c, 0x0d, 0x0e, 0x0f, 0x10};
    CHECK(if_ws_make_key(nonce, text, sizeof(text), &len) == 0 && len == 24);
    CHECK(if_ws_accept_key("dGhlIHNhbXBsZSBub25jZQ==", text, sizeof(text), &len) == 0);
    CHECK(strcmp(text, "s3pPLMBiTxaQ9kYGzzhZRbK+xOo=") == 0);
    CHECK(if_ws_verify_accept("dGhlIHNhbXBsZSBub25jZQ==", "s3pPLMBiTxaQ9kYGzzhZRbK+xOo=") == 0);
    CHECK(if_ws_verify_accept("dGhlIHNhbXBsZSBub25jZQ==", "wrong") != 0);
    CHECK(if_ws_handshake_request("example.com", "/chat", "dGhlIHNhbXBsZSBub25jZQ==", "chat", text, sizeof(text), &len) == 0);
    CHECK(strstr(text, "GET /chat HTTP/1.1\r\n") == text);
    CHECK(strstr(text, "Sec-WebSocket-Version: 13\r\n") != NULL);
    char extracted[256];
    size_t extracted_len = 0;
    CHECK(if_ws_extract_header(text, "sec-websocket-key", extracted, sizeof(extracted), &extracted_len) == 0);
    CHECK(strcmp(extracted, "dGhlIHNhbXBsZSBub25jZQ==") == 0);
    CHECK(if_ws_extract_header(text, "x-missing", extracted, sizeof(extracted), &extracted_len) == IF_ERR_NOT_FOUND);
    CHECK(if_ws_handshake_response("dGhlIHNhbXBsZSBub25jZQ==", "chat", text, sizeof(text), &len) == 0);
    CHECK(strstr(text, "101 Switching Protocols") != NULL);
    CHECK(if_ws_extract_header(text, "Sec-WebSocket-Accept", extracted, sizeof(extracted), &extracted_len) == 0);
    CHECK(strcmp(extracted, "s3pPLMBiTxaQ9kYGzzhZRbK+xOo=") == 0);
    uint8_t buf[70000];
    CHECK(if_ws_frame_encode(1, true, (const uint8_t *)"Hello", 5, NULL, buf, sizeof(buf), &len) == 0);
    check_bytes(buf, len, "810548656c6c6f");
    IllcaWsFrame frame;
    CHECK(if_ws_frame_parse(buf, len, &frame) == 0);
    CHECK(frame.fin && frame.opcode == 1 && !frame.masked && frame.payload_len == 5 && frame.header_len == 2);
    CHECK(if_ws_frame_payload(buf, len, &frame, decoded, sizeof(decoded), &decoded_len, &len) == 0);
    CHECK(decoded_len == 5 && memcmp(decoded, "Hello", 5) == 0);
    const uint8_t mask[4] = {0x37, 0xfa, 0x21, 0x3d};
    CHECK(if_ws_frame_encode(1, true, (const uint8_t *)"Hello", 5, mask, buf, sizeof(buf), &len) == 0);
    check_bytes(buf, len, "818537fa213d7f9f4d5158");
    CHECK(if_ws_frame_parse(buf, len, &frame) == 0 && frame.masked && frame.header_len == 6);
    size_t consumed = 0;
    CHECK(if_ws_frame_payload(buf, len, &frame, decoded, sizeof(decoded), &decoded_len, &consumed) == 0);
    CHECK(decoded_len == 5 && memcmp(decoded, "Hello", 5) == 0 && consumed == len);
    static uint8_t big[65536];
    memset(big, 'a', sizeof(big));
    CHECK(if_ws_frame_encode(2, true, big, 256, NULL, buf, sizeof(buf), &len) == 0);
    CHECK(buf[0] == 0x82 && buf[1] == 126 && buf[2] == 1 && buf[3] == 0 && len == 260);
    CHECK(if_ws_frame_encode(2, true, big, 65536, NULL, buf, sizeof(buf), &len) == 0);
    CHECK(buf[1] == 127 && len == 65546);
    CHECK(if_ws_frame_parse(buf, len, &frame) == 0 && frame.payload_len == 65536 && frame.header_len == 10);
    uint8_t nonminimal[] = {0x81, 126, 0, 5, 'H', 'e', 'l', 'l', 'o'};
    CHECK(if_ws_frame_parse(nonminimal, sizeof(nonminimal), &frame) != 0);
    uint8_t rsv[] = {0xc1, 0};
    CHECK(if_ws_frame_parse(rsv, sizeof(rsv), &frame) != 0);
    uint8_t bad_opcode[] = {0x83, 0};
    CHECK(if_ws_frame_parse(bad_opcode, sizeof(bad_opcode), &frame) != 0);
    CHECK(if_ws_frame_encode(9, false, (const uint8_t *)"x", 1, NULL, buf, sizeof(buf), &len) != 0);
    CHECK(if_ws_pong_encode((const uint8_t *)"Hello", 5, NULL, buf, sizeof(buf), &len) == 0);
    check_bytes(buf, len, "8a0548656c6c6f");
    CHECK(if_ws_utf8_valid((const uint8_t *)"hello", 5));
    CHECK(if_ws_utf8_valid((const uint8_t *)"\xe3\x81\x82", 3));
    CHECK(if_ws_utf8_valid((const uint8_t *)"\xf0\x9f\x98\x80", 4));
    CHECK(!if_ws_utf8_valid((const uint8_t *)"\xc0\x80", 2));
    CHECK(!if_ws_utf8_valid((const uint8_t *)"\xed\xa0\x80", 3));
    CHECK(!if_ws_utf8_valid((const uint8_t *)"\xe3\x81", 2));
    CHECK(!if_ws_utf8_valid((const uint8_t *)"\xf4\x90\x80\x80", 4));
    IllcaWsUtf8 utf8;
    if_ws_utf8_init(&utf8);
    CHECK(if_ws_utf8_feed(&utf8, (const uint8_t *)"\xe3", 1) == 0);
    CHECK(if_ws_utf8_feed(&utf8, (const uint8_t *)"\x81\x82", 2) == 0);
    CHECK(if_ws_utf8_finish(&utf8) == 0);
    IllcaWsAssembler *assembler = if_ws_assembler_new(1024);
    CHECK(assembler != NULL);
    uint8_t opcode = 0;
    const uint8_t *message = NULL;
    size_t message_len = 0;
    IllcaWsFrame frag1 = {false, 0, 1, false, 3, {0, 0, 0, 0}, 2};
    IllcaWsFrame ping = {true, 0, 9, false, 2, {0, 0, 0, 0}, 2};
    IllcaWsFrame frag2 = {true, 0, 0, false, 2, {0, 0, 0, 0}, 2};
    CHECK(if_ws_assembler_feed(assembler, &frag1, (const uint8_t *)"Hel", 3, &opcode, &message, &message_len) == 0);
    CHECK(if_ws_assembler_feed(assembler, &ping, (const uint8_t *)"hi", 2, &opcode, &message, &message_len) == IF_NET2_CONTROL);
    CHECK(opcode == 9 && message_len == 2 && memcmp(message, "hi", 2) == 0);
    CHECK(if_ws_assembler_feed(assembler, &frag2, (const uint8_t *)"lo", 2, &opcode, &message, &message_len) == IF_NET2_COMPLETE);
    CHECK(opcode == 1 && message_len == 5 && memcmp(message, "Hello", 5) == 0);
    CHECK(if_ws_assembler_feed(assembler, &frag2, (const uint8_t *)"lo", 2, &opcode, &message, &message_len) != 0);
    IllcaWsFrame bad_text = {true, 0, 1, false, 2, {0, 0, 0, 0}, 2};
    CHECK(if_ws_assembler_feed(assembler, &bad_text, (const uint8_t *)"\xff\xff", 2, &opcode, &message, &message_len) != 0);
    if_ws_assembler_destroy(assembler);
    CHECK(if_ws_close_encode(1000, "bye", buf, sizeof(buf), &len) == 0);
    check_bytes(buf, len, "03e8627965");
    uint16_t code = 0;
    char reason[128];
    size_t reason_len = 0;
    CHECK(if_ws_close_parse(buf, len, &code, reason, sizeof(reason), &reason_len) == 0);
    CHECK(code == 1000 && strcmp(reason, "bye") == 0);
    CHECK(if_ws_close_encode(1006, NULL, buf, sizeof(buf), &len) != 0);
    uint8_t one_byte_close[] = {3};
    CHECK(if_ws_close_parse(one_byte_close, 1, &code, reason, sizeof(reason), &reason_len) != 0);
    CHECK(if_ws_close_parse(NULL, 0, &code, reason, sizeof(reason), &reason_len) == 0 && code == 1005);
}
static void test_quic_varint(void) {
    uint8_t buf[64];
    size_t len = 0;
    uint64_t value = 0;
    size_t consumed = 0;
    struct { uint64_t value; const char *hex; } cases[] = {
        {37, "25"},
        {15293, "7bbd"},
        {494878333, "9d7f3e7d"},
        {151288809941952652ULL, "c2197c5eff14e88c"},
        {0, "00"},
        {63, "3f"},
        {64, "4040"},
        {16383, "7fff"},
        {16384, "80004000"},
        {1073741823, "bfffffff"},
        {1073741824, "c000000040000000"},
    };
    for (size_t i = 0; i < sizeof(cases) / sizeof(cases[0]); i++) {
        CHECK(if_quic_varint_encode(cases[i].value, buf, sizeof(buf), &len) == 0);
        check_bytes(buf, len, cases[i].hex);
        CHECK(if_quic_varint_decode(buf, len, &value, &consumed) == 0);
        CHECK(value == cases[i].value && consumed == len);
        CHECK(if_quic_varint_len(cases[i].value) == len);
    }
    uint8_t nonminimal[] = {0x40, 0x25};
    CHECK(if_quic_varint_decode(nonminimal, 2, &value, &consumed) == 0 && value == 37);
    CHECK(if_quic_varint_decode(buf, 0, &value, &consumed) == IF_NET2_NEED_MORE);
    CHECK(if_quic_varint_encode(4611686018427387904ULL, buf, sizeof(buf), &len) != 0);
    CHECK(if_quic_packet_number_decode(0x9b32, 2, 0xa82f30ea, &value) == 0);
    CHECK(value == 0xa82f9b32ULL);
    CHECK(if_quic_packet_number_encode(0xac5c02, 0xabe8b3, buf, sizeof(buf), &len) == 0);
    check_bytes(buf, len, "5c02");
    CHECK(if_quic_packet_number_encode(10, 9, buf, sizeof(buf), &len) == 0 && len == 1 && buf[0] == 10);
}
static void test_quic_packets_frames(void) {
    uint8_t buf[4096];
    size_t len = 0;
    const uint8_t dcid[] = {0x83, 0x94, 0xc8, 0xf0, 0x3e, 0x51, 0x57, 0x08};
    const uint8_t scid[] = {0x01, 0x02, 0x03, 0x04};
    CHECK(if_quic_long_header_encode(0, 1, dcid, sizeof(dcid), scid, sizeof(scid), NULL, 0, 1200, 4, buf, sizeof(buf), &len) == 0);
    CHECK(buf[0] == 0xc3);
    IllcaQuicPacketHeader header;
    CHECK(if_quic_header_parse(buf, len, 0, &header) == 0);
    CHECK(header.long_header && header.packet_type == 0 && header.version == 1);
    CHECK(header.dcid_len == 8 && memcmp(header.dcid, dcid, 8) == 0);
    CHECK(header.scid_len == 4 && header.length == 1200 && header.packet_number_len == 4 && header.header_len == len);
    const uint8_t token[] = {9, 8, 7};
    CHECK(if_quic_long_header_encode(0, 1, dcid, sizeof(dcid), scid, sizeof(scid), token, sizeof(token), 100, 2, buf, sizeof(buf), &len) == 0);
    CHECK(if_quic_header_parse(buf, len, 0, &header) == 0);
    CHECK(header.token_len == 3 && memcmp(header.token, token, 3) == 0 && header.packet_number_len == 2);
    CHECK(if_quic_long_header_encode(3, 1, dcid, sizeof(dcid), scid, sizeof(scid), NULL, 0, 0, 0, buf, sizeof(buf), &len) == 0);
    CHECK(if_quic_header_parse(buf, len, 0, &header) == 0 && header.packet_type == 3);
    CHECK(if_quic_short_header_encode(dcid, sizeof(dcid), 2, true, true, buf, sizeof(buf), &len) == 0);
    CHECK(buf[0] == 0x65 && len == 9);
    CHECK(if_quic_header_parse(buf, len, sizeof(dcid), &header) == 0);
    CHECK(!header.long_header && header.spin_bit && header.key_phase && header.packet_number_len == 2);
    CHECK(memcmp(header.dcid, dcid, sizeof(dcid)) == 0);
    uint8_t bad[] = {0x00, 1, 2};
    CHECK(if_quic_header_parse(bad, sizeof(bad), 0, &header) != 0);
    IllcaQuicFrame frame;
    size_t consumed = 0;
    CHECK(if_quic_frame_encode_simple(0x01, 0, 0, 0, NULL, 0, false, buf, sizeof(buf), &len) == 0 && len == 1 && buf[0] == 1);
    CHECK(if_quic_frame_parse(buf, len, &frame, &consumed) == 0 && frame.type == 1 && consumed == 1);
    CHECK(if_quic_frame_encode_simple(0x06, 100, 0, 0, (const uint8_t *)"crypto-data", 11, false, buf, sizeof(buf), &len) == 0);
    CHECK(if_quic_frame_parse(buf, len, &frame, &consumed) == 0);
    CHECK(frame.type == 6 && frame.offset == 100 && frame.data_len == 11 && memcmp(frame.data, "crypto-data", 11) == 0);
    CHECK(if_quic_frame_encode_simple(0x08, 4, 10, 0, (const uint8_t *)"hello", 5, true, buf, sizeof(buf), &len) == 0);
    CHECK(buf[0] == 0x0f);
    CHECK(if_quic_frame_parse(buf, len, &frame, &consumed) == 0);
    CHECK(frame.stream_id == 4 && frame.offset == 10 && frame.fin && frame.data_len == 5);
    uint64_t ranges[] = {10, 2, 5, 0};
    CHECK(if_quic_ack_encode(100, 25, ranges, 2, buf, sizeof(buf), &len) == 0);
    CHECK(if_quic_frame_parse(buf, len, &frame, &consumed) == 0);
    CHECK(frame.type == 2 && frame.largest_ack == 100 && frame.ack_delay == 25 && frame.range_count == 2);
    CHECK(frame.ranges[0] == 10 && frame.ranges[1] == 2 && frame.ranges[2] == 5);
    CHECK(if_quic_frame_encode_simple(0x10, 1000000, 0, 0, NULL, 0, false, buf, sizeof(buf), &len) == 0);
    CHECK(if_quic_frame_parse(buf, len, &frame, &consumed) == 0 && frame.type == 0x10 && frame.value == 1000000);
    CHECK(if_quic_frame_encode_simple(0x11, 8, 5000, 0, NULL, 0, false, buf, sizeof(buf), &len) == 0);
    CHECK(if_quic_frame_parse(buf, len, &frame, &consumed) == 0 && frame.stream_id == 8 && frame.value == 5000);
    CHECK(if_quic_frame_encode_simple(0x04, 4, 7, 123, NULL, 0, false, buf, sizeof(buf), &len) == 0);
    CHECK(if_quic_frame_parse(buf, len, &frame, &consumed) == 0 && frame.stream_id == 4 && frame.error_code == 7 && frame.value == 123);
    CHECK(if_quic_frame_encode_simple(0x1c, 10, 6, 0, (const uint8_t *)"oops", 4, false, buf, sizeof(buf), &len) == 0);
    CHECK(if_quic_frame_parse(buf, len, &frame, &consumed) == 0 && frame.error_code == 10 && frame.value == 6 && frame.data_len == 4);
    const uint8_t challenge[8] = {1, 2, 3, 4, 5, 6, 7, 8};
    CHECK(if_quic_frame_encode_simple(0x1a, 0, 0, 0, challenge, 8, false, buf, sizeof(buf), &len) == 0);
    CHECK(if_quic_frame_parse(buf, len, &frame, &consumed) == 0 && frame.data_len == 8 && memcmp(frame.data, challenge, 8) == 0);
    uint8_t cid_and_token[20];
    memcpy(cid_and_token, dcid, 4);
    memset(cid_and_token + 4, 0x5a, 16);
    CHECK(if_quic_frame_encode_simple(0x18, 2, 1, 4, cid_and_token, sizeof(cid_and_token), false, buf, sizeof(buf), &len) == 0);
    CHECK(if_quic_frame_parse(buf, len, &frame, &consumed) == 0);
    CHECK(frame.value == 2 && frame.offset == 1 && frame.stream_id == 4 && frame.data_len == 20);
    CHECK(if_quic_frame_encode_simple(0x1e, 0, 0, 0, NULL, 0, false, buf, sizeof(buf), &len) == 0);
    CHECK(if_quic_frame_parse(buf, len, &frame, &consumed) == 0 && frame.type == 0x1e);
    CHECK(if_quic_frame_encode_simple(0x31, 0, 0, 0, (const uint8_t *)"dgram", 5, false, buf, sizeof(buf), &len) == 0);
    CHECK(if_quic_frame_parse(buf, len, &frame, &consumed) == 0 && frame.type == 0x31 && frame.data_len == 5);
    uint8_t unknown[] = {0x40, 0x99};
    CHECK(if_quic_frame_parse(unknown, sizeof(unknown), &frame, &consumed) == IF_ERR_UNSUPPORTED);
    IllcaQuicCryptoOps ops = {NULL, NULL, NULL, NULL};
    CHECK(if_quic_protect_packet(&ops, buf, 1, buf, 1, buf, sizeof(buf), &len) == IF_ERR_UNSUPPORTED);
    CHECK(if_quic_unprotect_packet(NULL, buf, 1, buf, 1, buf, sizeof(buf), &len) == IF_ERR_UNSUPPORTED);
}
static void test_qpack_h3(void) {
    uint8_t buf[4096];
    size_t len = 0;
    uint64_t value = 0;
    size_t consumed = 0;
    CHECK(if_qpack_prefix_int_encode(10, 5, 0, buf, sizeof(buf), &len) == 0);
    check_bytes(buf, len, "0a");
    CHECK(if_qpack_prefix_int_encode(1337, 5, 0, buf, sizeof(buf), &len) == 0);
    check_bytes(buf, len, "1f9a0a");
    CHECK(if_qpack_prefix_int_decode(buf, len, 5, &value, &consumed) == 0 && value == 1337);
    const char *name = NULL;
    const char *val = NULL;
    CHECK(if_qpack_static_entry(0, &name, &val) == 0 && strcmp(name, ":authority") == 0);
    CHECK(if_qpack_static_entry(17, &name, &val) == 0 && strcmp(name, ":method") == 0 && strcmp(val, "GET") == 0);
    CHECK(if_qpack_static_entry(98, &name, &val) == 0 && strcmp(name, "x-frame-options") == 0 && strcmp(val, "sameorigin") == 0);
    CHECK(if_qpack_static_entry(99, &name, &val) != 0);
    IllcaNet2Header headers[] = {{":method", "GET", false}, {":scheme", "https", false}, {":path", "/", false}, {":authority", "www.example.com", false}, {"x-custom", "value", false}, {"authorization", "Bearer x", true}};
    CHECK(if_qpack_encode(headers, 6, false, buf, sizeof(buf), &len) == 0);
    CHECK(buf[0] == 0 && buf[1] == 0 && buf[2] == 0xd1 && buf[3] == 0xd7 && buf[4] == 0xc1 && buf[5] == 0x50);
    IllcaNet2OwnedHeader *out = NULL;
    size_t count = 0;
    CHECK(if_qpack_decode(buf, len, &out, &count) == 0 && count == 6);
    if (count == 6) {
        check_header(&out[0], ":method", "GET");
        check_header(&out[3], ":authority", "www.example.com");
        check_header(&out[4], "x-custom", "value");
        check_header(&out[5], "authorization", "Bearer x");
    }
    if_net2_headers_free(out, count);
    CHECK(if_qpack_encode(headers, 6, true, buf, sizeof(buf), &len) == 0);
    CHECK(if_qpack_decode(buf, len, &out, &count) == 0 && count == 6);
    if (count == 6) check_header(&out[3], ":authority", "www.example.com");
    if_net2_headers_free(out, count);
    uint8_t rfc_block[64];
    size_t rfc_len = unhex("0000510b2f696e6465782e68746d6c", rfc_block);
    CHECK(if_qpack_decode(rfc_block, rfc_len, &out, &count) == 0 && count == 1);
    if (count == 1) check_header(&out[0], ":path", "/index.html");
    if_net2_headers_free(out, count);
    uint8_t dynamic_block[] = {0x01, 0x00, 0x80};
    CHECK(if_qpack_decode(dynamic_block, sizeof(dynamic_block), &out, &count) == IF_ERR_UNSUPPORTED);
    CHECK(if_h3_headers_frame_encode(headers, 4, true, buf, sizeof(buf), &len) == 0);
    uint64_t frame_type = 0;
    const uint8_t *payload = NULL;
    size_t payload_len = 0;
    CHECK(if_h3_frame_parse(buf, len, &frame_type, &payload, &payload_len, &consumed) == 0);
    CHECK(frame_type == 1 && consumed == len);
    CHECK(if_h3_headers_frame_decode(payload, payload_len, &out, &count) == 0 && count == 4);
    if_net2_headers_free(out, count);
    CHECK(if_h3_frame_encode(0x00, (const uint8_t *)"body", 4, buf, sizeof(buf), &len) == 0);
    check_bytes(buf, len, "0004626f6479");
    CHECK(if_h3_frame_parse(buf, len - 1, &frame_type, &payload, &payload_len, &consumed) == IF_NET2_NEED_MORE);
    uint64_t ids[] = {0x01, 0x06, 0x07};
    uint64_t values[] = {4096, 100, 16};
    CHECK(if_h3_settings_encode(ids, values, 3, buf, sizeof(buf), &len) == 0);
    CHECK(if_h3_frame_parse(buf, len, &frame_type, &payload, &payload_len, &consumed) == 0 && frame_type == 4);
    uint64_t ids_out[8];
    uint64_t values_out[8];
    CHECK(if_h3_settings_parse(payload, payload_len, ids_out, values_out, 8, &count) == 0);
    CHECK(count == 3 && ids_out[0] == 1 && values_out[0] == 4096 && ids_out[2] == 7 && values_out[2] == 16);
    uint64_t reserved_id[] = {0x02};
    uint64_t reserved_value[] = {1};
    CHECK(if_h3_settings_encode(reserved_id, reserved_value, 1, buf, sizeof(buf), &len) != 0);
    CHECK(if_h3_goaway_encode(8, buf, sizeof(buf), &len) == 0);
    check_bytes(buf, len, "070108");
    CHECK(if_h3_push_promise_encode(3, headers, 1, false, buf, sizeof(buf), &len) == 0);
    CHECK(if_h3_frame_parse(buf, len, &frame_type, &payload, &payload_len, &consumed) == 0 && frame_type == 5);
    CHECK(payload_len >= 1 && payload[0] == 3);
}
int main(void) {
    test_h2_frames();
    test_hpack_rfc(false);
    test_hpack_rfc(true);
    test_hpack_more();
    test_h2_stream();
    test_websocket();
    test_quic_varint();
    test_quic_packets_frames();
    test_qpack_h3();
    printf("test_net2: %d checks, %d failures\n", checks, failures);
    return failures == 0 ? 0 : 1;
}
