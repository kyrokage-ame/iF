#ifndef IF_NET2_H
#define IF_NET2_H
#include <stddef.h>
#include <stdint.h>
#include <stdbool.h>
#ifdef __cplusplus
extern "C" {
#endif
#define IF_NET2_NEED_MORE 1
#define IF_NET2_COMPLETE 1
#define IF_NET2_CONTROL 2
typedef struct { const char *name; const char *value; bool never_index; } IllcaNet2Header;
typedef struct { char *name; char *value; } IllcaNet2OwnedHeader;
void if_net2_headers_free(IllcaNet2OwnedHeader *headers, size_t count);
int if_h2_client_preface(uint8_t *out, size_t cap, size_t *out_len);
bool if_h2_is_client_preface(const uint8_t *data, size_t len);
typedef struct { uint32_t length; uint8_t type; uint8_t flags; uint32_t stream_id; size_t header_len; const uint8_t *payload; } IllcaH2Frame;
int if_h2_frame_encode(uint8_t type, uint8_t flags, uint32_t stream_id, const uint8_t *payload, size_t payload_len, uint8_t *out, size_t cap, size_t *out_len);
int if_h2_frame_parse(const uint8_t *data, size_t len, IllcaH2Frame *out, size_t *consumed);
int if_h2_settings_encode(const uint16_t *ids, const uint32_t *values, size_t count, bool ack, uint8_t *out, size_t cap, size_t *out_len);
int if_h2_settings_parse(const uint8_t *payload, size_t len, uint8_t flags, uint16_t *ids, uint32_t *values, size_t cap, size_t *out_count);
int if_h2_ping_encode(const uint8_t opaque_data[8], bool ack, uint8_t *out, size_t cap, size_t *out_len);
int if_h2_ping_parse(const uint8_t *payload, size_t len, uint8_t opaque_out[8]);
int if_h2_goaway_encode(uint32_t last_stream_id, uint32_t error_code, const uint8_t *debug_data, size_t debug_len, uint8_t *out, size_t cap, size_t *out_len);
int if_h2_goaway_parse(const uint8_t *payload, size_t len, uint32_t *last_stream_id, uint32_t *error_code, const uint8_t **debug_data, size_t *debug_len);
int if_h2_rst_stream_encode(uint32_t stream_id, uint32_t error_code, uint8_t *out, size_t cap, size_t *out_len);
int if_h2_rst_stream_parse(const uint8_t *payload, size_t len, uint32_t *error_code);
int if_h2_window_update_encode(uint32_t stream_id, uint32_t increment, uint8_t *out, size_t cap, size_t *out_len);
int if_h2_window_update_parse(const uint8_t *payload, size_t len, uint32_t *increment);
int if_h2_priority_encode(uint32_t stream_id, uint32_t dependency, uint8_t weight, bool exclusive, uint8_t *out, size_t cap, size_t *out_len);
int if_h2_priority_parse(const uint8_t *payload, size_t len, uint32_t *dependency, uint8_t *weight, bool *exclusive);
int if_h2_headers_block(const uint8_t *payload, size_t len, uint8_t flags, const uint8_t **block, size_t *block_len, uint32_t *dependency, uint8_t *weight, bool *exclusive);
int if_h2_data_payload(const uint8_t *payload, size_t len, uint8_t flags, const uint8_t **data, size_t *data_len);
double if_h2_priority_share(uint8_t weight, uint32_t total_weight);
typedef struct IllcaHpackEncoder IllcaHpackEncoder;
typedef struct IllcaHpackDecoder IllcaHpackDecoder;
IllcaHpackEncoder *if_hpack_encoder_new(size_t max_table_size);
void if_hpack_encoder_destroy(IllcaHpackEncoder *e);
IllcaHpackDecoder *if_hpack_decoder_new(size_t max_table_size);
void if_hpack_decoder_destroy(IllcaHpackDecoder *d);
int if_hpack_encoder_set_table_size(IllcaHpackEncoder *e, size_t size, uint8_t *out, size_t cap, size_t *out_len);
int if_hpack_decoder_set_max_table_size(IllcaHpackDecoder *d, size_t size);
int if_hpack_encode(IllcaHpackEncoder *e, const IllcaNet2Header *headers, size_t count, bool use_huffman, uint8_t *out, size_t cap, size_t *out_len);
int if_hpack_decode(IllcaHpackDecoder *d, const uint8_t *data, size_t len, IllcaNet2OwnedHeader **out_headers, size_t *out_count);
size_t if_hpack_encoder_dynamic_count(const IllcaHpackEncoder *e);
size_t if_hpack_decoder_dynamic_count(const IllcaHpackDecoder *d);
size_t if_hpack_encoder_dynamic_size(const IllcaHpackEncoder *e);
size_t if_hpack_decoder_dynamic_size(const IllcaHpackDecoder *d);
int if_hpack_static_entry(size_t index, const char **name, const char **value);
int if_hpack_encode_integer(uint64_t value, uint8_t prefix_bits, uint8_t prefix_value, uint8_t *out, size_t cap, size_t *out_len);
int if_hpack_decode_integer(const uint8_t *data, size_t len, uint8_t prefix_bits, uint64_t *value, size_t *consumed);
int if_hpack_huffman_encode(const uint8_t *data, size_t len, uint8_t *out, size_t cap, size_t *out_len);
int if_hpack_huffman_decode(const uint8_t *data, size_t len, uint8_t *out, size_t cap, size_t *out_len);
int if_hpack_string_encode(const uint8_t *data, size_t len, bool use_huffman, uint8_t *out, size_t cap, size_t *out_len);
int if_hpack_string_decode(const uint8_t *data, size_t len, uint8_t *out, size_t cap, size_t *out_len, size_t *consumed);
enum { IF_H2_STREAM_IDLE = 0, IF_H2_STREAM_RESERVED_LOCAL = 1, IF_H2_STREAM_RESERVED_REMOTE = 2, IF_H2_STREAM_OPEN = 3, IF_H2_STREAM_HALF_CLOSED_LOCAL = 4, IF_H2_STREAM_HALF_CLOSED_REMOTE = 5, IF_H2_STREAM_CLOSED = 6 };
typedef struct { uint32_t id; int state; int64_t send_window; int64_t recv_window; uint32_t dependency; uint8_t weight; bool exclusive; } IllcaH2Stream;
typedef struct { int64_t send_window; int64_t recv_window; int64_t initial_send_window; int64_t initial_recv_window; } IllcaH2Flow;
void if_h2_flow_init(IllcaH2Flow *flow, int64_t initial_window);
void if_h2_stream_init(IllcaH2Stream *stream, uint32_t id, const IllcaH2Flow *flow);
int if_h2_stream_send_headers(IllcaH2Stream *stream, bool end_stream);
int if_h2_stream_recv_headers(IllcaH2Stream *stream, bool end_stream);
int if_h2_stream_send_data(IllcaH2Stream *stream, IllcaH2Flow *flow, size_t len, bool end_stream);
int if_h2_stream_recv_data(IllcaH2Stream *stream, IllcaH2Flow *flow, size_t len, bool end_stream);
int if_h2_stream_send_rst(IllcaH2Stream *stream);
int if_h2_stream_recv_rst(IllcaH2Stream *stream);
int if_h2_stream_window_update(IllcaH2Stream *stream, uint32_t increment);
int if_h2_flow_window_update(IllcaH2Flow *flow, uint32_t increment);
int if_h2_flow_set_initial_send_window(IllcaH2Flow *flow, IllcaH2Stream *streams, size_t count, int64_t new_initial);
int if_ws_sha1(const uint8_t *data, size_t len, uint8_t out[20]);
int if_ws_base64_encode(const uint8_t *data, size_t len, char *out, size_t cap, size_t *out_len);
int if_ws_base64_decode(const char *data, size_t len, uint8_t *out, size_t cap, size_t *out_len);
int if_ws_make_key(const uint8_t nonce[16], char *out, size_t cap, size_t *out_len);
int if_ws_accept_key(const char *key, char *out, size_t cap, size_t *out_len);
int if_ws_verify_accept(const char *key, const char *accept);
int if_ws_handshake_request(const char *host, const char *path, const char *key, const char *subprotocol, char *out, size_t cap, size_t *out_len);
int if_ws_handshake_response(const char *key, const char *subprotocol, char *out, size_t cap, size_t *out_len);
int if_ws_extract_header(const char *headers, const char *name, char *out, size_t cap, size_t *out_len);
typedef struct { bool fin; uint8_t rsv; uint8_t opcode; bool masked; uint64_t payload_len; uint8_t mask_key[4]; size_t header_len; } IllcaWsFrame;
int if_ws_frame_encode(uint8_t opcode, bool fin, const uint8_t *payload, size_t payload_len, const uint8_t *mask_key, uint8_t *out, size_t cap, size_t *out_len);
int if_ws_frame_parse(const uint8_t *data, size_t len, IllcaWsFrame *out);
int if_ws_frame_payload(const uint8_t *data, size_t len, const IllcaWsFrame *frame, uint8_t *out, size_t cap, size_t *out_len, size_t *consumed);
bool if_ws_utf8_valid(const uint8_t *data, size_t len);
typedef struct { uint32_t codepoint; uint32_t minimum; uint8_t remaining; } IllcaWsUtf8;
void if_ws_utf8_init(IllcaWsUtf8 *state);
int if_ws_utf8_feed(IllcaWsUtf8 *state, const uint8_t *data, size_t len);
int if_ws_utf8_finish(const IllcaWsUtf8 *state);
typedef struct IllcaWsAssembler IllcaWsAssembler;
IllcaWsAssembler *if_ws_assembler_new(size_t max_message);
void if_ws_assembler_destroy(IllcaWsAssembler *a);
int if_ws_assembler_feed(IllcaWsAssembler *a, const IllcaWsFrame *frame, const uint8_t *payload, size_t payload_len, uint8_t *out_opcode, const uint8_t **out_data, size_t *out_len);
void if_ws_assembler_reset(IllcaWsAssembler *a);
int if_ws_close_encode(uint16_t code, const char *reason, uint8_t *out, size_t cap, size_t *out_len);
int if_ws_close_parse(const uint8_t *payload, size_t len, uint16_t *code, char *reason, size_t cap, size_t *reason_len);
int if_ws_pong_encode(const uint8_t *ping_payload, size_t len, const uint8_t *mask_key, uint8_t *out, size_t cap, size_t *out_len);
size_t if_quic_varint_len(uint64_t value);
int if_quic_varint_encode(uint64_t value, uint8_t *out, size_t cap, size_t *out_len);
int if_quic_varint_decode(const uint8_t *data, size_t len, uint64_t *value, size_t *consumed);
int if_quic_packet_number_encode(uint64_t packet_number, uint64_t largest_acked, uint8_t *out, size_t cap, size_t *out_len);
int if_quic_packet_number_decode(uint64_t truncated, size_t pn_len, uint64_t largest_received, uint64_t *packet_number);
typedef struct { bool long_header; uint8_t packet_type; uint32_t version; uint8_t dcid[20]; uint8_t dcid_len; uint8_t scid[20]; uint8_t scid_len; const uint8_t *token; size_t token_len; uint64_t length; uint8_t packet_number_len; bool spin_bit; bool key_phase; size_t header_len; } IllcaQuicPacketHeader;
int if_quic_long_header_encode(uint8_t packet_type, uint32_t version, const uint8_t *dcid, size_t dcid_len, const uint8_t *scid, size_t scid_len, const uint8_t *token, size_t token_len, uint64_t length, uint8_t packet_number_len, uint8_t *out, size_t cap, size_t *out_len);
int if_quic_short_header_encode(const uint8_t *dcid, size_t dcid_len, uint8_t packet_number_len, bool spin_bit, bool key_phase, uint8_t *out, size_t cap, size_t *out_len);
int if_quic_header_parse(const uint8_t *data, size_t len, size_t short_dcid_len, IllcaQuicPacketHeader *out);
typedef struct { uint64_t type; uint64_t stream_id; uint64_t offset; uint64_t error_code; uint64_t value; uint64_t largest_ack; uint64_t ack_delay; size_t range_count; uint64_t ranges[32]; bool fin; const uint8_t *data; size_t data_len; } IllcaQuicFrame;
int if_quic_frame_encode_simple(uint64_t type, uint64_t a, uint64_t b, uint64_t c, const uint8_t *data, size_t data_len, bool fin, uint8_t *out, size_t cap, size_t *out_len);
int if_quic_ack_encode(uint64_t largest_ack, uint64_t ack_delay, const uint64_t *ranges, size_t range_count, uint8_t *out, size_t cap, size_t *out_len);
int if_quic_frame_parse(const uint8_t *data, size_t len, IllcaQuicFrame *out, size_t *consumed);
int if_qpack_prefix_int_encode(uint64_t value, uint8_t prefix_bits, uint8_t prefix_value, uint8_t *out, size_t cap, size_t *out_len);
int if_qpack_prefix_int_decode(const uint8_t *data, size_t len, uint8_t prefix_bits, uint64_t *value, size_t *consumed);
int if_qpack_static_entry(size_t index, const char **name, const char **value);
int if_qpack_encode(const IllcaNet2Header *headers, size_t count, bool use_huffman, uint8_t *out, size_t cap, size_t *out_len);
int if_qpack_decode(const uint8_t *data, size_t len, IllcaNet2OwnedHeader **out_headers, size_t *out_count);
int if_h3_frame_encode(uint64_t type, const uint8_t *payload, size_t payload_len, uint8_t *out, size_t cap, size_t *out_len);
int if_h3_frame_parse(const uint8_t *data, size_t len, uint64_t *type, const uint8_t **payload, size_t *payload_len, size_t *consumed);
int if_h3_settings_encode(const uint64_t *ids, const uint64_t *values, size_t count, uint8_t *out, size_t cap, size_t *out_len);
int if_h3_settings_parse(const uint8_t *payload, size_t len, uint64_t *ids, uint64_t *values, size_t cap, size_t *out_count);
int if_h3_headers_frame_encode(const IllcaNet2Header *headers, size_t count, bool use_huffman, uint8_t *out, size_t cap, size_t *out_len);
int if_h3_headers_frame_decode(const uint8_t *payload, size_t len, IllcaNet2OwnedHeader **out_headers, size_t *out_count);
int if_h3_goaway_encode(uint64_t stream_id, uint8_t *out, size_t cap, size_t *out_len);
int if_h3_push_promise_encode(uint64_t push_id, const IllcaNet2Header *headers, size_t count, bool use_huffman, uint8_t *out, size_t cap, size_t *out_len);
typedef int (*IllcaQuicCryptoFn)(void *ud, const uint8_t *header, size_t header_len, const uint8_t *payload, size_t payload_len, uint8_t *out, size_t cap, size_t *out_len);
typedef struct { void *ud; IllcaQuicCryptoFn encrypt; IllcaQuicCryptoFn decrypt; IllcaQuicCryptoFn header_protect; } IllcaQuicCryptoOps;
int if_quic_protect_packet(const IllcaQuicCryptoOps *ops, const uint8_t *header, size_t header_len, const uint8_t *payload, size_t payload_len, uint8_t *out, size_t cap, size_t *out_len);
int if_quic_unprotect_packet(const IllcaQuicCryptoOps *ops, const uint8_t *header, size_t header_len, const uint8_t *payload, size_t payload_len, uint8_t *out, size_t cap, size_t *out_len);
typedef struct IllcaWsConn IllcaWsConn;
int if_ws_connect(const char *url, const char *subprotocol, int timeout_ms, IllcaWsConn **out_conn, uint8_t *err, size_t errcap);
int if_ws_send(IllcaWsConn *conn, uint8_t opcode, const uint8_t *data, size_t len);
int if_ws_recv(IllcaWsConn *conn, uint8_t *out_opcode, uint8_t **out_data, size_t *out_len);
int if_ws_close(IllcaWsConn *conn, uint16_t code, const char *reason);
void if_ws_destroy(IllcaWsConn *conn);
const char *if_ws_selected_protocol(IllcaWsConn *conn);
const char *if_ws_extensions(IllcaWsConn *conn);
#ifdef __cplusplus

}
#endif
#endif
