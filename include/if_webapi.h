#ifndef IF_WEBAPI_H
#define IF_WEBAPI_H

#include "if_drm.h"
#include <stddef.h>
#include <stdint.h>
#include <stdbool.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct IllcaWaTextDecoder IllcaWaTextDecoder;
typedef struct IllcaWaUrlSearchParams IllcaWaUrlSearchParams;
typedef struct IllcaWaHeaders IllcaWaHeaders;
typedef struct IllcaWaBlob IllcaWaBlob;
typedef struct IllcaWaFormData IllcaWaFormData;
typedef struct IllcaWaRequest IllcaWaRequest;
typedef struct IllcaWaResponse IllcaWaResponse;
typedef struct IllcaWaWebStorage IllcaWaWebStorage;
typedef struct IllcaWaCookieJar IllcaWaCookieJar;
typedef struct IllcaWaHistory IllcaWaHistory;
typedef struct IllcaWaCacheStorage IllcaWaCacheStorage;
typedef struct IllcaWaCache IllcaWaCache;
typedef struct IllcaWaIdbManager IllcaWaIdbManager;
typedef struct IllcaWaIdbDatabase IllcaWaIdbDatabase;
typedef struct IllcaWaIdbTransaction IllcaWaIdbTransaction;
typedef struct IllcaEaExtContext IllcaEaExtContext;
typedef struct IllcaEaPort IllcaEaPort;

typedef void (*IllcaEaEventFn)(void *ud, const char *event, const char *payload_json);
typedef int (*IllcaEaDecisionFn)(void *ud, const char *request_json);
typedef int (*IllcaEaExecutorFn)(void *ud, int tab_id, const char *code, const char *world, char **out_result_json);
typedef int (*IllcaEaMessageFn)(void *ud, const char *message_json, const char *sender_json, char **out_response_json);
typedef int (*IllcaEaSuggestionFn)(void *ud, const char *text, char **out_suggestions_json);

enum {
    IF_WA_OK = 0,
    IF_WA_ERR_OOM = -1,
    IF_WA_ERR_INVALID = -2,
    IF_WA_ERR_PARSE = -3,
    IF_WA_ERR_IO = -4,
    IF_WA_ERR_NETWORK = -5,
    IF_WA_ERR_UNSUPPORTED = -6,
    IF_WA_ERR_NOT_FOUND = -8
};
enum {
    IF_WA_COOKIE_SAME_SITE_STRICT = 0,
    IF_WA_COOKIE_SAME_SITE_LAX = 1,
    IF_WA_COOKIE_SAME_SITE_NONE = 2
};
enum {
    IF_WA_COOKIE_CONTEXT_SAME_SITE = 0,
    IF_WA_COOKIE_CONTEXT_CROSS_SITE_TOP_LEVEL = 1,
    IF_WA_COOKIE_CONTEXT_CROSS_SITE_SUBRESOURCE = 2
};
enum {
    IF_EA_STORAGE_LOCAL = 0,
    IF_EA_STORAGE_SYNC = 1,
    IF_EA_STORAGE_SESSION = 2
};
enum {
    IF_EA_DNR_NONE = 0,
    IF_EA_DNR_ALLOW = 1,
    IF_EA_DNR_BLOCK = 2,
    IF_EA_DNR_REDIRECT = 3,
    IF_EA_DNR_UPGRADE_SCHEME = 4,
    IF_EA_DNR_MODIFY_HEADERS = 5,
    IF_EA_DNR_ALLOW_ALL_REQUESTS = 6
};

void if_wa_free(void *p);
int64_t if_wa_now_ms(void);
int if_wa_btoa(const unsigned char *input, size_t len, char **out);
int if_wa_atob(const char *input, unsigned char **out, size_t *out_len);
int if_wa_text_encode(const uint16_t *input, size_t len, unsigned char **out, size_t *out_len);
int if_wa_text_encode_utf8(const char *input, unsigned char **out, size_t *out_len);
int if_wa_text_encode_into(const uint16_t *input, size_t len, unsigned char *dst, size_t cap, size_t *out_read, size_t *out_written);
IllcaWaTextDecoder *if_wa_decoder_new(const char *label, bool fatal, bool ignore_bom);
void if_wa_decoder_destroy(IllcaWaTextDecoder *d);
int if_wa_decoder_encoding(const IllcaWaTextDecoder *d, char **out);
int if_wa_decoder_decode(IllcaWaTextDecoder *d, const unsigned char *data, size_t len, bool stream, char **out);
bool if_wa_decoder_fatal(const IllcaWaTextDecoder *d);
bool if_wa_decoder_ignore_bom(const IllcaWaTextDecoder *d);
int if_wa_decoder_reset(IllcaWaTextDecoder *d);
int if_wa_text_decode_b64(const char *label, const char *b64, bool fatal, bool ignore_bom, char **out);
int if_wa_text_encode_label(const char *label, const char *utf8, uint8_t **out, size_t *out_len);
int if_wa_text_decode(const char *label, const unsigned char *data, size_t len, bool fatal, bool ignore_bom, char **out);
IllcaWaUrlSearchParams *if_wa_usp_new(const char *init);
void if_wa_usp_destroy(IllcaWaUrlSearchParams *p);
IllcaWaUrlSearchParams *if_wa_usp_clone(const IllcaWaUrlSearchParams *p);
int if_wa_usp_append(IllcaWaUrlSearchParams *p, const char *name, const char *value);
int if_wa_usp_set(IllcaWaUrlSearchParams *p, const char *name, const char *value);
int if_wa_usp_get(const IllcaWaUrlSearchParams *p, const char *name, char **out);
int if_wa_usp_get_all(const IllcaWaUrlSearchParams *p, const char *name, char **out);
bool if_wa_usp_has(const IllcaWaUrlSearchParams *p, const char *name, const char *value);
int if_wa_usp_delete(IllcaWaUrlSearchParams *p, const char *name, const char *value);
size_t if_wa_usp_size(const IllcaWaUrlSearchParams *p);
int if_wa_usp_entry_at(const IllcaWaUrlSearchParams *p, size_t idx, char **out_name, char **out_value);
void if_wa_usp_sort(IllcaWaUrlSearchParams *p);
int if_wa_usp_to_string(const IllcaWaUrlSearchParams *p, char **out);
IllcaWaHeaders *if_wa_headers_new(void);
void if_wa_headers_destroy(IllcaWaHeaders *h);
IllcaWaHeaders *if_wa_headers_clone(const IllcaWaHeaders *h);
int if_wa_headers_append(IllcaWaHeaders *h, const char *name, const char *value);
int if_wa_headers_set(IllcaWaHeaders *h, const char *name, const char *value);
int if_wa_headers_get(const IllcaWaHeaders *h, const char *name, char **out);
int if_wa_headers_get_set_cookie(const IllcaWaHeaders *h, char **out);
bool if_wa_headers_has(const IllcaWaHeaders *h, const char *name);
int if_wa_headers_delete(IllcaWaHeaders *h, const char *name);
size_t if_wa_headers_count(const IllcaWaHeaders *h);
int if_wa_headers_entry_at(const IllcaWaHeaders *h, size_t idx, char **out_name, char **out_value);
int if_wa_headers_from_pairs(IllcaWaHeaders *h, const char *text);
int if_wa_headers_to_string(const IllcaWaHeaders *h, char **out);
IllcaWaBlob *if_wa_blob_new(const unsigned char *data, size_t len, const char *typ);
IllcaWaBlob *if_wa_blob_new_text(const char *text, const char *typ);
IllcaWaBlob *if_wa_file_new(const unsigned char *data, size_t len, const char *name, const char *typ, int64_t last_modified);
void if_wa_blob_destroy(IllcaWaBlob *b);
size_t if_wa_blob_size(const IllcaWaBlob *b);
int if_wa_blob_type(const IllcaWaBlob *b, char **out);
int if_wa_blob_name(const IllcaWaBlob *b, char **out);
int64_t if_wa_blob_last_modified(const IllcaWaBlob *b);
bool if_wa_blob_is_file(const IllcaWaBlob *b);
IllcaWaBlob *if_wa_blob_slice(const IllcaWaBlob *b, int64_t start_in, int64_t end_in, bool has_end, const char *typ);
size_t if_wa_blob_read(const IllcaWaBlob *b, size_t offset, unsigned char *dst, size_t cap);
int if_wa_blob_array_buffer(const IllcaWaBlob *b, unsigned char **out, size_t *out_len);
int if_wa_blob_text(const IllcaWaBlob *b, char **out);
IllcaWaBlob *if_wa_blob_concat(const IllcaWaBlob *const *parts, size_t count, const char *typ);
IllcaWaFormData *if_wa_form_new(void);
void if_wa_form_destroy(IllcaWaFormData *f);
int if_wa_form_append(IllcaWaFormData *f, const char *name, const char *value);
int if_wa_form_append_file(IllcaWaFormData *f, const char *name, const char *filename, const char *content_type, const unsigned char *data, size_t len);
int if_wa_form_append_blob(IllcaWaFormData *f, const char *name, const IllcaWaBlob *blob, const char *filename);
int if_wa_form_set(IllcaWaFormData *f, const char *name, const char *value);
int if_wa_form_get(const IllcaWaFormData *f, const char *name, char **out);
int if_wa_form_get_all(const IllcaWaFormData *f, const char *name, char **out);
bool if_wa_form_has(const IllcaWaFormData *f, const char *name);
int if_wa_form_delete(IllcaWaFormData *f, const char *name);
size_t if_wa_form_count(const IllcaWaFormData *f);
int if_wa_form_entry_at(const IllcaWaFormData *f, size_t idx, char **out_name, char **out_value, char **out_filename, char **out_content_type, bool *out_is_file);
int if_wa_form_multipart(const IllcaWaFormData *f, const char *boundary_in, unsigned char **out, size_t *out_len, char **out_boundary);
IllcaWaFormData *if_wa_form_parse_multipart(const unsigned char *data, size_t len, const char *content_type);
int if_wa_form_urlencoded(const IllcaWaFormData *f, char **out);
IllcaWaFormData *if_wa_form_parse_urlencoded(const char *text);
IllcaWaRequest *if_wa_request_new(const char *method, const char *url, const unsigned char *body, size_t body_len, bool has_body);
void if_wa_request_destroy(IllcaWaRequest *r);
IllcaWaRequest *if_wa_request_clone(const IllcaWaRequest *r);
int if_wa_request_method(const IllcaWaRequest *r, char **out);
int if_wa_request_url(const IllcaWaRequest *r, char **out);
IllcaWaHeaders *if_wa_request_headers(IllcaWaRequest *r);
int if_wa_request_set_option(IllcaWaRequest *r, const char *key, const char *value);
int if_wa_request_get_option(const IllcaWaRequest *r, const char *key, char **out);
bool if_wa_request_body_used(const IllcaWaRequest *r);
int if_wa_request_text(IllcaWaRequest *r, char **out);
int if_wa_request_array_buffer(IllcaWaRequest *r, unsigned char **out, size_t *out_len);
IllcaWaFormData *if_wa_request_form_data(IllcaWaRequest *r);
IllcaWaResponse *if_wa_response_new(const unsigned char *body, size_t body_len, bool has_body, int status, const char *status_text, const char *url);
IllcaWaResponse *if_wa_response_error(void);
IllcaWaResponse *if_wa_response_redirect(const char *url, int status);
IllcaWaResponse *if_wa_response_json(const char *json, int status);
void if_wa_response_destroy(IllcaWaResponse *r);
IllcaWaResponse *if_wa_response_clone(const IllcaWaResponse *r);
int if_wa_response_status(const IllcaWaResponse *r);
bool if_wa_response_ok(const IllcaWaResponse *r);
int if_wa_response_status_text(const IllcaWaResponse *r, char **out);
int if_wa_response_url(const IllcaWaResponse *r, char **out);
int if_wa_response_type(const IllcaWaResponse *r, char **out);
bool if_wa_response_redirected(const IllcaWaResponse *r);
void if_wa_response_set_redirected(IllcaWaResponse *r, bool redirected);
IllcaWaHeaders *if_wa_response_headers(IllcaWaResponse *r);
bool if_wa_response_body_used(const IllcaWaResponse *r);
int if_wa_response_text(IllcaWaResponse *r, char **out);
int if_wa_response_array_buffer(IllcaWaResponse *r, unsigned char **out, size_t *out_len);
IllcaWaBlob *if_wa_response_blob(IllcaWaResponse *r);
IllcaWaFormData *if_wa_response_form_data(IllcaWaResponse *r);
IllcaWaWebStorage *if_wa_storage_open(const char *path, size_t quota);
void if_wa_storage_close(IllcaWaWebStorage *ws);
void if_wa_storage_set_quota(IllcaWaWebStorage *ws, size_t quota);
size_t if_wa_storage_quota(const IllcaWaWebStorage *ws);
int if_wa_storage_get(IllcaWaWebStorage *ws, const char *origin, bool session, const char *key, char **out);
int if_wa_storage_set(IllcaWaWebStorage *ws, const char *origin, bool session, const char *key, const char *value);
int if_wa_storage_remove(IllcaWaWebStorage *ws, const char *origin, bool session, const char *key);
int if_wa_storage_clear(IllcaWaWebStorage *ws, const char *origin, bool session);
size_t if_wa_storage_length(IllcaWaWebStorage *ws, const char *origin, bool session);
int if_wa_storage_key_at(IllcaWaWebStorage *ws, const char *origin, bool session, size_t idx, char **out);
size_t if_wa_storage_usage(IllcaWaWebStorage *ws, const char *origin, bool session);
size_t if_wa_storage_origin_count(const IllcaWaWebStorage *ws, bool session);
int if_wa_storage_origin_at(const IllcaWaWebStorage *ws, bool session, size_t idx, char **out);
int if_wa_storage_flush(IllcaWaWebStorage *ws);
void if_wa_storage_clear_session(IllcaWaWebStorage *ws);
int if_wa_parse_http_date(const char *text, int64_t *out_epoch);
int if_wa_format_http_date(int64_t epoch, char **out);
IllcaWaCookieJar *if_wa_cookie_jar_new(void);
void if_wa_cookie_jar_destroy(IllcaWaCookieJar *jar);
int if_wa_cookie_set(IllcaWaCookieJar *jar, const char *url, const char *set_cookie, int64_t now_epoch);
int if_wa_cookie_header(IllcaWaCookieJar *jar, const char *url, int context, bool from_script, int64_t now_epoch, char **out);
size_t if_wa_cookie_count(IllcaWaCookieJar *jar, int64_t now_epoch);
int if_wa_cookie_at(const IllcaWaCookieJar *jar, size_t idx, char **out_name, char **out_value, char **out_domain, char **out_path, int64_t *out_expires, bool *out_secure, bool *out_http_only, bool *out_host_only, int *out_same_site);
int if_wa_cookie_remove(IllcaWaCookieJar *jar, const char *name, const char *domain, const char *path);
void if_wa_cookie_clear(IllcaWaCookieJar *jar);
int if_wa_cookie_save(const IllcaWaCookieJar *jar, const char *path);
int if_wa_cookie_load(IllcaWaCookieJar *jar, const char *path);
IllcaWaHistory *if_wa_history_new(size_t max_entries);
void if_wa_history_destroy(IllcaWaHistory *h);
int if_wa_history_push(IllcaWaHistory *h, const char *url, const char *title, const char *state);
int if_wa_history_replace(IllcaWaHistory *h, const char *url, const char *title, const char *state);
size_t if_wa_history_length(const IllcaWaHistory *h);
int64_t if_wa_history_index(const IllcaWaHistory *h);
int if_wa_history_current(const IllcaWaHistory *h, char **out_url, char **out_title, char **out_state);
int if_wa_history_entry_at(const IllcaWaHistory *h, size_t idx, char **out_url, char **out_title, char **out_state);
int if_wa_history_go(IllcaWaHistory *h, int64_t delta);
int if_wa_history_back(IllcaWaHistory *h);
int if_wa_history_forward(IllcaWaHistory *h);
bool if_wa_history_can_back(const IllcaWaHistory *h);
bool if_wa_history_can_forward(const IllcaWaHistory *h);
int if_wa_history_set_scroll(IllcaWaHistory *h, double x, double y);
int if_wa_history_get_scroll(const IllcaWaHistory *h, double *out_x, double *out_y);
IllcaWaCacheStorage *if_wa_cache_storage_new(void);
void if_wa_cache_storage_destroy(IllcaWaCacheStorage *cs);
IllcaWaCache *if_wa_cache_open(IllcaWaCacheStorage *cs, const char *name);
bool if_wa_cache_has(IllcaWaCacheStorage *cs, const char *name);
bool if_wa_cache_delete_storage(IllcaWaCacheStorage *cs, const char *name);
int if_wa_cache_keys(const IllcaWaCacheStorage *cs, char **out);
int if_wa_cache_name(const IllcaWaCache *cache, char **out);
int if_wa_cache_put(IllcaWaCache *cache, const char *url, const char *method, int status, const char *status_text, const char *headers_text, const unsigned char *body, size_t body_len);
int if_wa_cache_put_response(IllcaWaCache *cache, const char *url, const IllcaWaResponse *response);
IllcaWaResponse *if_wa_cache_match(const IllcaWaCache *cache, const char *url, bool ignore_search);
size_t if_wa_cache_match_all_count(const IllcaWaCache *cache, const char *url, bool ignore_search);
bool if_wa_cache_delete(IllcaWaCache *cache, const char *url, bool ignore_search);
int if_wa_cache_entry_keys(const IllcaWaCache *cache, char **out);
size_t if_wa_cache_count(const IllcaWaCache *cache);
IllcaWaResponse *if_wa_cache_storage_match(IllcaWaCacheStorage *cs, const char *url, bool ignore_search);
size_t if_wa_cache_storage_usage(const IllcaWaCacheStorage *cs);
int if_wa_cache_storage_save(const IllcaWaCacheStorage *cs, const char *path);
int if_wa_cache_storage_load(IllcaWaCacheStorage *cs, const char *path);
IllcaWaIdbManager *if_wa_idb_open_manager(const char *path);
void if_wa_idb_close_manager(IllcaWaIdbManager *mgr);
int if_wa_idb_flush(IllcaWaIdbManager *mgr);
IllcaWaIdbDatabase *if_wa_idb_open(IllcaWaIdbManager *mgr, const char *name, uint64_t version, bool *out_upgraded);
int if_wa_idb_delete_database(IllcaWaIdbManager *mgr, const char *name);
uint64_t if_wa_idb_database_version(const IllcaWaIdbDatabase *db);
int if_wa_idb_store_names(const IllcaWaIdbDatabase *db, char **out);
int if_wa_idb_create_store(IllcaWaIdbManager *mgr, IllcaWaIdbDatabase *db, const char *name, const char *key_path, bool auto_increment);
int if_wa_idb_delete_store(IllcaWaIdbManager *mgr, IllcaWaIdbDatabase *db, const char *name);
int if_wa_idb_create_index(IllcaWaIdbManager *mgr, IllcaWaIdbDatabase *db, const char *store_name, const char *index_name, const char *key_path, bool unique, bool multi_entry);
int if_wa_idb_delete_index(IllcaWaIdbManager *mgr, IllcaWaIdbDatabase *db, const char *store_name, const char *index_name);
int if_wa_idb_index_names(IllcaWaIdbDatabase *db, const char *store_name, char **out);
int if_wa_idb_put(IllcaWaIdbManager *mgr, IllcaWaIdbDatabase *db, const char *store_name, const char *key, const char *value_json, char **out_key);
int if_wa_idb_add(IllcaWaIdbManager *mgr, IllcaWaIdbDatabase *db, const char *store_name, const char *key, const char *value_json, char **out_key);
int if_wa_idb_get(IllcaWaIdbDatabase *db, const char *store_name, const char *key, char **out);
int if_wa_idb_delete(IllcaWaIdbManager *mgr, IllcaWaIdbDatabase *db, const char *store_name, const char *key);
int if_wa_idb_clear(IllcaWaIdbManager *mgr, IllcaWaIdbDatabase *db, const char *store_name);
int64_t if_wa_idb_count(IllcaWaIdbDatabase *db, const char *store_name);
int if_wa_idb_get_all(IllcaWaIdbDatabase *db, const char *store_name, const char *lower, bool lower_open, const char *upper, bool upper_open, size_t limit, char **out);
int if_wa_idb_get_all_keys(IllcaWaIdbDatabase *db, const char *store_name, const char *lower, bool lower_open, const char *upper, bool upper_open, char **out);
int if_wa_idb_index_get(IllcaWaIdbDatabase *db, const char *store_name, const char *index_name, const char *index_value, char **out);
int if_wa_idb_index_get_all(IllcaWaIdbDatabase *db, const char *store_name, const char *index_name, const char *index_value, char **out);
IllcaWaIdbTransaction *if_wa_idb_transaction_begin(IllcaWaIdbDatabase *db, const char *store_names_csv, int mode);
void if_wa_idb_transaction_destroy(IllcaWaIdbTransaction *tx);
bool if_wa_idb_transaction_active(IllcaWaIdbTransaction *tx);
int if_wa_idb_transaction_set_idle_timeout(IllcaWaIdbTransaction *tx, int64_t timeout_ms);
int if_wa_idb_tx_put(IllcaWaIdbTransaction *tx, const char *store_name, const char *key, const char *value_json, char **out_key);
int if_wa_idb_tx_get(IllcaWaIdbTransaction *tx, const char *store_name, const char *key, char **out);
int if_wa_idb_tx_delete(IllcaWaIdbTransaction *tx, const char *store_name, const char *key);
int if_wa_idb_transaction_commit(IllcaWaIdbManager *mgr, IllcaWaIdbTransaction *tx);
int if_wa_idb_transaction_abort(IllcaWaIdbTransaction *tx);

void if_ea_free(void *p);
IllcaEaExtContext *if_ea_context_new(const char *id, const char *name, const char *version);
void if_ea_context_destroy(IllcaEaExtContext *ctx_in);
int if_ea_add_listener(IllcaEaExtContext *ctx, const char *event, IllcaEaEventFn fn_ptr, void *ud);
int if_ea_remove_listeners(IllcaEaExtContext *ctx, const char *event);
size_t if_ea_event_count(const IllcaEaExtContext *ctx, const char *event);
int if_ea_event_at(const IllcaEaExtContext *ctx, size_t idx, char **out_event, char **out_payload);
void if_ea_event_clear(IllcaEaExtContext *ctx);
int if_ea_last_error(const IllcaEaExtContext *ctx, char **out);
void if_ea_clear_last_error(IllcaEaExtContext *ctx);
int if_ea_storage_open(IllcaEaExtContext *ctx, const char *path);
int if_ea_storage_get(IllcaEaExtContext *ctx, int kind, const char *keys_csv, const char *defaults_json, char **out);
int64_t if_ea_storage_get_bytes_in_use(IllcaEaExtContext *ctx, int kind, const char *keys_csv);
int if_ea_storage_set(IllcaEaExtContext *ctx, int kind, const char *items_json);
int if_ea_storage_remove(IllcaEaExtContext *ctx, int kind, const char *keys_csv);
int if_ea_storage_clear(IllcaEaExtContext *ctx, int kind);
int if_ea_storage_keys(IllcaEaExtContext *ctx, int kind, char **out);
int if_ea_storage_quota(IllcaEaExtContext *ctx, int kind, size_t *out_total, size_t *out_item, size_t *out_max_items);
int if_ea_permissions_grant_initial(IllcaEaExtContext *ctx, const char *permissions_csv, const char *origins_csv);
bool if_ea_permissions_contains(IllcaEaExtContext *ctx, const char *permissions_csv, const char *origins_csv);
void if_ea_permissions_set_decision_handler(IllcaEaExtContext *ctx, IllcaEaDecisionFn fn_ptr, void *ud);
int if_ea_permissions_request(IllcaEaExtContext *ctx, const char *permissions_csv, const char *origins_csv, bool *out_granted);
int if_ea_permissions_remove(IllcaEaExtContext *ctx, const char *permissions_csv, const char *origins_csv, bool *out_removed);
int if_ea_permissions_get_all(const IllcaEaExtContext *ctx, char **out);
int if_ea_runtime_id(const IllcaEaExtContext *ctx, char **out);
int if_ea_runtime_set_manifest(IllcaEaExtContext *ctx, const char *manifest_json);
int if_ea_runtime_get_manifest(const IllcaEaExtContext *ctx, char **out);
int if_ea_runtime_get_url(const IllcaEaExtContext *ctx, const char *path, char **out);
int if_ea_runtime_on_installed(IllcaEaExtContext *ctx, const char *reason, const char *previous_version);
void if_ea_runtime_on_startup(IllcaEaExtContext *ctx);
void if_ea_runtime_on_suspend(IllcaEaExtContext *ctx);
void if_ea_runtime_set_message_handler(IllcaEaExtContext *ctx, IllcaEaMessageFn fn_ptr, void *ud);
int if_ea_runtime_send_message(IllcaEaExtContext *ctx, const char *message_json, const char *sender_json, char **out_response);
int if_ea_runtime_connect(IllcaEaExtContext *ctx, const char *name, IllcaEaPort **out_local, IllcaEaPort **out_remote);
int if_ea_port_name(const IllcaEaPort *port, char **out);
void if_ea_port_set_on_message(IllcaEaPort *port, IllcaEaEventFn fn_ptr, void *ud);
void if_ea_port_set_on_disconnect(IllcaEaPort *port, IllcaEaEventFn fn_ptr, void *ud);
int if_ea_port_post_message(IllcaEaPort *port, const char *message_json);
size_t if_ea_port_inbox_count(const IllcaEaPort *port);
int if_ea_port_inbox_at(const IllcaEaPort *port, size_t idx, char **out);
int if_ea_port_disconnect(IllcaEaPort *port);
bool if_ea_port_disconnected(const IllcaEaPort *port);
int if_ea_cookies_set(IllcaEaExtContext *ctx, const char *url, const char *name, const char *value, const char *domain, const char *path, bool secure, bool http_only, const char *same_site, int64_t expiration_date, int64_t now_epoch);
int if_ea_cookies_set_from_header(IllcaEaExtContext *ctx, const char *url, const char *set_cookie, int64_t now_epoch);
int if_ea_cookies_get(IllcaEaExtContext *ctx, const char *url, const char *name, int64_t now_epoch, char **out);
int if_ea_cookies_get_all(IllcaEaExtContext *ctx, const char *domain, const char *name, int secure_filter, int session_filter, int64_t now_epoch, char **out);
int if_ea_cookies_remove(IllcaEaExtContext *ctx, const char *url, const char *name, int64_t now_epoch, bool *out_removed);
int if_ea_cookies_header(IllcaEaExtContext *ctx, const char *url, int context, int64_t now_epoch, char **out);
int if_ea_bookmarks_create(IllcaEaExtContext *ctx, const char *parent_id, const char *title, const char *url, int index, char **out_id);
int if_ea_bookmarks_get(IllcaEaExtContext *ctx, const char *id, char **out);
int if_ea_bookmarks_get_children(IllcaEaExtContext *ctx, const char *id, char **out);
int if_ea_bookmarks_get_tree(IllcaEaExtContext *ctx, char **out);
int if_ea_bookmarks_get_subtree(IllcaEaExtContext *ctx, const char *id, char **out);
int if_ea_bookmarks_update(IllcaEaExtContext *ctx, const char *id, const char *title, const char *url);
int if_ea_bookmarks_move(IllcaEaExtContext *ctx, const char *id, const char *parent_id, int index);
int if_ea_bookmarks_remove(IllcaEaExtContext *ctx, const char *id);
int if_ea_bookmarks_remove_tree(IllcaEaExtContext *ctx, const char *id);
int if_ea_bookmarks_search(IllcaEaExtContext *ctx, const char *query, char **out);
size_t if_ea_bookmarks_count(const IllcaEaExtContext *ctx);
int if_ea_history_add_url(IllcaEaExtContext *ctx, const char *url, const char *title, int64_t visit_time, bool typed);
int if_ea_history_search(IllcaEaExtContext *ctx, const char *text, int64_t start_time, int64_t end_time, int max_results, char **out);
int if_ea_history_get_visits(IllcaEaExtContext *ctx, const char *url, char **out);
int if_ea_history_delete_url(IllcaEaExtContext *ctx, const char *url);
int if_ea_history_delete_range(IllcaEaExtContext *ctx, int64_t start_time, int64_t end_time);
int if_ea_history_delete_all(IllcaEaExtContext *ctx);
size_t if_ea_history_count(const IllcaEaExtContext *ctx);
int if_ea_top_sites_get(IllcaEaExtContext *ctx, int max_results, char **out);
int if_ea_reading_list_add(IllcaEaExtContext *ctx, const char *url, const char *title, bool has_been_read);
int if_ea_reading_list_update(IllcaEaExtContext *ctx, const char *url, const char *title, int has_been_read);
int if_ea_reading_list_remove(IllcaEaExtContext *ctx, const char *url);
int if_ea_reading_list_query(IllcaEaExtContext *ctx, const char *url, const char *title, int has_been_read, char **out);
int if_ea_downloads_download(IllcaEaExtContext *ctx, const char *url, const char *filename, int64_t total_bytes, int *out_id);
int if_ea_downloads_progress(IllcaEaExtContext *ctx, int id, int64_t bytes_delta, int64_t total_bytes);
int if_ea_downloads_pause(IllcaEaExtContext *ctx, int id);
int if_ea_downloads_resume(IllcaEaExtContext *ctx, int id);
int if_ea_downloads_cancel(IllcaEaExtContext *ctx, int id);
int if_ea_downloads_fail(IllcaEaExtContext *ctx, int id, const char *error_name, bool can_resume);
int if_ea_downloads_search(IllcaEaExtContext *ctx, const char *query, const char *state, int limit, char **out);
int if_ea_downloads_erase(IllcaEaExtContext *ctx, int id, int *out_erased);
int if_ea_downloads_remove_file(IllcaEaExtContext *ctx, int id);
int if_ea_downloads_set_danger(IllcaEaExtContext *ctx, int id, const char *danger);
int if_ea_downloads_accept_danger(IllcaEaExtContext *ctx, int id);
int if_ea_alarms_create(IllcaEaExtContext *ctx, const char *name, int64_t when_ms, double delay_minutes, double period_minutes, int64_t now_ms);
int if_ea_alarms_get(IllcaEaExtContext *ctx, const char *name, char **out);
int if_ea_alarms_get_all(IllcaEaExtContext *ctx, char **out);
int if_ea_alarms_clear(IllcaEaExtContext *ctx, const char *name, bool *out_cleared);
int if_ea_alarms_clear_all(IllcaEaExtContext *ctx, bool *out_cleared);
int if_ea_alarms_tick(IllcaEaExtContext *ctx, int64_t now_ms, int *out_fired);
int64_t if_ea_alarms_next_fire(const IllcaEaExtContext *ctx);
int if_ea_notifications_create(IllcaEaExtContext *ctx, const char *id, const char *typ, const char *title, const char *message, const char *icon_url, int priority, const char *buttons_csv, bool require_interaction, bool silent, char **out_id);
int if_ea_notifications_update(IllcaEaExtContext *ctx, const char *id, const char *title, const char *message, int priority, bool *out_updated);
int if_ea_notifications_clear(IllcaEaExtContext *ctx, const char *id, bool *out_cleared);
int if_ea_notifications_get_all(IllcaEaExtContext *ctx, char **out);
int if_ea_notifications_click(IllcaEaExtContext *ctx, const char *id);
int if_ea_notifications_button_click(IllcaEaExtContext *ctx, const char *id, int button_index);
int if_ea_notifications_get_permission_level(const IllcaEaExtContext *ctx, char **out);
int if_ea_notifications_set_permission_level(IllcaEaExtContext *ctx, const char *level);
int if_ea_context_menus_create(IllcaEaExtContext *ctx, const char *id, const char *title, const char *parent_id, const char *contexts_csv, const char *typ, bool checked, bool enabled, const char *document_url_patterns_csv, const char *target_url_patterns_csv, char **out_id);
int if_ea_context_menus_update(IllcaEaExtContext *ctx, const char *id, const char *title, int checked, int enabled, int visible);
int if_ea_context_menus_remove(IllcaEaExtContext *ctx, const char *id);
int if_ea_context_menus_remove_all(IllcaEaExtContext *ctx);
size_t if_ea_context_menus_count(const IllcaEaExtContext *ctx);
int if_ea_context_menus_visible(IllcaEaExtContext *ctx, const char *context, const char *page_url, const char *target_url, char **out_ids);
int if_ea_context_menus_click(IllcaEaExtContext *ctx, const char *id, const char *page_url, const char *selection_text, const char *link_url, int tab_id);
int if_ea_context_menus_checked(IllcaEaExtContext *ctx, const char *id);
int if_ea_commands_register(IllcaEaExtContext *ctx, const char *name, const char *description, const char *shortcut);
int if_ea_commands_get_all(IllcaEaExtContext *ctx, char **out);
int if_ea_commands_dispatch_shortcut(IllcaEaExtContext *ctx, const char *shortcut, int tab_id);
int if_ea_commands_update_shortcut(IllcaEaExtContext *ctx, const char *name, const char *shortcut);
int if_ea_omnibox_set_default_suggestion(IllcaEaExtContext *ctx, const char *description);
void if_ea_omnibox_set_suggestion_handler(IllcaEaExtContext *ctx, IllcaEaSuggestionFn fn_ptr, void *ud);
void if_ea_omnibox_input_started(IllcaEaExtContext *ctx);
int if_ea_omnibox_input_changed(IllcaEaExtContext *ctx, const char *text, char **out_suggestions);
int if_ea_omnibox_set_suggestions(IllcaEaExtContext *ctx, const char *suggestions_json);
int if_ea_omnibox_input_entered(IllcaEaExtContext *ctx, const char *text, const char *disposition);
void if_ea_omnibox_input_cancelled(IllcaEaExtContext *ctx);
int if_ea_omnibox_default_suggestion(const IllcaEaExtContext *ctx, char **out);
int if_ea_sessions_get_recently_closed(IllcaEaExtContext *ctx, int max_results, char **out);
int if_ea_sessions_get_devices(IllcaEaExtContext *ctx, char **out);
int if_ea_sessions_max_results(void);
int if_ea_windows_create(IllcaEaExtContext *ctx, const char *url, const char *typ, bool focused, bool incognito, int top, int left, int width, int height, int *out_id);
int if_ea_windows_get(IllcaEaExtContext *ctx, int id, bool populate, char **out);
int if_ea_windows_get_current(IllcaEaExtContext *ctx, bool populate, char **out);
int if_ea_windows_get_last_focused(IllcaEaExtContext *ctx, bool populate, char **out);
int if_ea_windows_get_all(IllcaEaExtContext *ctx, bool populate, const char *window_types_csv, char **out);
int if_ea_windows_update(IllcaEaExtContext *ctx, int id, int focused, const char *state, int top, int left, int width, int height, bool draw_attention);
int if_ea_windows_remove(IllcaEaExtContext *ctx, int id);
int if_ea_tabs_create(IllcaEaExtContext *ctx, int window_id_in, const char *url, bool active, bool pinned, int opener_tab_id, int *out_id);
int if_ea_tabs_get(IllcaEaExtContext *ctx, int id, char **out);
int if_ea_tabs_get_current(IllcaEaExtContext *ctx, char **out);
int if_ea_tabs_query(IllcaEaExtContext *ctx, int active, int pinned, int highlighted, int window_id, bool current_window, const char *url_pattern, const char *title_pattern, const char *status, int group_id, char **out);
int if_ea_tabs_update(IllcaEaExtContext *ctx, int id, const char *url, const char *title, int active, int pinned, int muted, int highlighted, int auto_discardable);
int if_ea_tabs_set_status(IllcaEaExtContext *ctx, int id, const char *status, const char *fav_icon_url, int audible);
int if_ea_tabs_move(IllcaEaExtContext *ctx, int id, int window_id_in, int index);
int if_ea_tabs_remove(IllcaEaExtContext *ctx, int id);
int if_ea_tabs_duplicate(IllcaEaExtContext *ctx, int id, int *out_id);
int if_ea_tabs_highlight(IllcaEaExtContext *ctx, int window_id, const char *tab_ids_csv);
int if_ea_tabs_reload(IllcaEaExtContext *ctx, int id, bool bypass_cache);
int if_ea_tabs_discard(IllcaEaExtContext *ctx, int id);
int if_ea_tabs_go_back(IllcaEaExtContext *ctx, int id);
int if_ea_tabs_go_forward(IllcaEaExtContext *ctx, int id);
int if_ea_tabs_send_message(IllcaEaExtContext *ctx, int id, const char *message_json, char **out_response);
int if_ea_sessions_restore(IllcaEaExtContext *ctx, const char *session_id, int *out_tab_id, int *out_window_id);
int if_ea_tabs_group(IllcaEaExtContext *ctx, const char *tab_ids_csv, int group_id_in, int window_id_in, int *out_group_id);
int if_ea_tabs_ungroup(IllcaEaExtContext *ctx, const char *tab_ids_csv);
int if_ea_tab_groups_get(IllcaEaExtContext *ctx, int id, char **out);
int if_ea_tab_groups_query(IllcaEaExtContext *ctx, int window_id, const char *title, const char *color, int collapsed, char **out);
int if_ea_tab_groups_update(IllcaEaExtContext *ctx, int id, const char *title, const char *color, int collapsed);
int if_ea_tab_groups_move(IllcaEaExtContext *ctx, int id, int window_id, int index);
int if_ea_action_set_badge_text(IllcaEaExtContext *ctx, int tab_id, const char *text);
int if_ea_action_get_badge_text(IllcaEaExtContext *ctx, int tab_id, char **out);
int if_ea_action_set_badge_background_color(IllcaEaExtContext *ctx, int tab_id, const char *color);
int if_ea_action_get_badge_background_color(IllcaEaExtContext *ctx, int tab_id, char **out);
int if_ea_action_set_title(IllcaEaExtContext *ctx, int tab_id, const char *title);
int if_ea_action_get_title(IllcaEaExtContext *ctx, int tab_id, char **out);
int if_ea_action_set_icon(IllcaEaExtContext *ctx, int tab_id, const char *icon);
int if_ea_action_get_icon(IllcaEaExtContext *ctx, int tab_id, char **out);
int if_ea_action_set_popup(IllcaEaExtContext *ctx, int tab_id, const char *popup);
int if_ea_action_get_popup(IllcaEaExtContext *ctx, int tab_id, char **out);
int if_ea_action_enable(IllcaEaExtContext *ctx, int tab_id);
int if_ea_action_disable(IllcaEaExtContext *ctx, int tab_id);
bool if_ea_action_is_enabled(IllcaEaExtContext *ctx, int tab_id);
int if_ea_action_click(IllcaEaExtContext *ctx, int tab_id);
int if_ea_action_open_popup(IllcaEaExtContext *ctx, int window_id);
int if_ea_identity_set_accounts(IllcaEaExtContext *ctx, const char *accounts_csv, const char *profile_email, const char *profile_id);
int if_ea_identity_get_accounts(IllcaEaExtContext *ctx, char **out);
int if_ea_identity_get_profile_user_info(const IllcaEaExtContext *ctx, char **out);
int if_ea_identity_grant_token(IllcaEaExtContext *ctx, const char *account, const char *scopes_csv, const char *token, int64_t expires_ms);
int if_ea_identity_get_auth_token(IllcaEaExtContext *ctx, bool interactive, const char *account, const char *scopes_csv, int64_t now_ms, char **out_token, char **out_granted_scopes);
int if_ea_identity_remove_cached_auth_token(IllcaEaExtContext *ctx, const char *token);
int if_ea_identity_clear_all_cached_auth_tokens(IllcaEaExtContext *ctx);
int if_ea_identity_launch_web_auth_flow(IllcaEaExtContext *ctx, const char *url, bool interactive);
int if_ea_identity_complete_web_auth_flow(IllcaEaExtContext *ctx, const char *redirect_url, char **out_token);
int if_ea_identity_get_redirect_url(const IllcaEaExtContext *ctx, const char *path, char **out);
int if_ea_management_install(IllcaEaExtContext *ctx, const char *id, const char *name, const char *version, const char *description, const char *typ, const char *install_type, const char *permissions_csv, const char *host_permissions_csv, const char *homepage_url, const char *update_url);
int if_ea_management_get(IllcaEaExtContext *ctx, const char *id, char **out);
int if_ea_management_get_all(IllcaEaExtContext *ctx, char **out);
int if_ea_management_get_self(IllcaEaExtContext *ctx, char **out);
int if_ea_management_set_enabled(IllcaEaExtContext *ctx, const char *id, bool enabled);
int if_ea_management_uninstall(IllcaEaExtContext *ctx, const char *id, bool show_confirm_dialog);
int if_ea_management_uninstall_self(IllcaEaExtContext *ctx, bool show_confirm_dialog);
int if_ea_management_create_app_shortcut(IllcaEaExtContext *ctx, const char *id);
int if_ea_management_launch_app(IllcaEaExtContext *ctx, const char *id);
void if_ea_scripting_set_executor(IllcaEaExtContext *ctx, IllcaEaExecutorFn fn_ptr, void *ud);
int if_ea_scripting_execute_script(IllcaEaExtContext *ctx, int tab_id, const char *code, const char *files_csv, const char *world, bool all_frames, char **out_results);
int if_ea_scripting_insert_css(IllcaEaExtContext *ctx, int tab_id, const char *css, const char *files_csv, const char *origin);
int if_ea_scripting_remove_css(IllcaEaExtContext *ctx, int tab_id, const char *css, const char *files_csv, const char *origin);
size_t if_ea_scripting_css_count(const IllcaEaExtContext *ctx, int tab_id);
int if_ea_scripting_register_content_scripts(IllcaEaExtContext *ctx, const char *id, const char *matches_csv, const char *js_csv, const char *css_csv, const char *run_at, bool all_frames, bool persist);
int if_ea_scripting_unregister_content_scripts(IllcaEaExtContext *ctx, const char *ids_csv);
int if_ea_scripting_get_registered_content_scripts(IllcaEaExtContext *ctx, const char *ids_csv, char **out);
int if_ea_scripting_update_content_scripts(IllcaEaExtContext *ctx, const char *id, const char *matches_csv, const char *js_csv, const char *css_csv, const char *run_at);
int if_ea_scripting_matching_content_scripts(IllcaEaExtContext *ctx, const char *url, char **out_ids);
int if_ea_dnr_is_regex_supported(const char *regex, bool case_sensitive, bool *out_supported, char **out_reason);
bool if_ea_dnr_regex_matches(const char *regex, const char *text, bool case_sensitive);
bool if_ea_dnr_url_filter_matches(const char *filter, const char *url, bool case_sensitive);
int if_ea_dnr_add_rule(IllcaEaExtContext *ctx, bool session, int id, int priority, const char *action, const char *redirect_url, const char *regex_substitution, const char *url_filter, const char *regex_filter, bool case_sensitive, const char *resource_types_csv, const char *excluded_resource_types_csv, const char *request_domains_csv, const char *excluded_request_domains_csv, const char *initiator_domains_csv, const char *request_methods_csv, const char *tab_ids_csv, const char *header_ops);
int if_ea_dnr_remove_rules(IllcaEaExtContext *ctx, bool session, const char *ids_csv, int *out_removed);
int if_ea_dnr_update_rules(IllcaEaExtContext *ctx, bool session, const char *remove_ids_csv);
int if_ea_dnr_get_rules(IllcaEaExtContext *ctx, bool session, char **out);
size_t if_ea_dnr_rule_count(const IllcaEaExtContext *ctx, bool session);
int if_ea_dnr_evaluate(IllcaEaExtContext *ctx, const char *url, const char *resource_type, const char *method, const char *initiator_url, int tab_id, int *out_action, int *out_rule_id, char **out_redirect, char **out_headers);
int if_ea_dnr_get_matched_rules(IllcaEaExtContext *ctx, char **out);
void if_ea_dnr_clear_matched_rules(IllcaEaExtContext *ctx);
int if_ea_dnr_set_extension_action_options(IllcaEaExtContext *ctx, bool display_action_count_as_badge_text);

typedef struct IllcaWaEmeKeys IllcaWaEmeKeys;
typedef struct IllcaWaEmeSession IllcaWaEmeSession;
typedef void (*IllcaWaEmeSystemsChangedFn)(void *ctx, const char *systems_json, uint64_t revision);
enum {
    IF_WA_EME_KIND_CLEARKEY = 0,
    IF_WA_EME_KIND_IF_DRM = 1,
    IF_WA_EME_KIND_PLATFORM = 2,
    IF_WA_EME_INIT_CENC = 1,
    IF_WA_EME_INIT_KEYIDS = 2,
    IF_WA_EME_INIT_WEBM = 4,
    IF_WA_EME_SESSION_TEMPORARY = 1,
    IF_WA_EME_SESSION_PERSISTENT_LICENSE = 2,
    IF_WA_EME_SESSION_PERSISTENT_USAGE_RECORD = 4,
    IF_WA_EME_SCHEME_CENC = 1,
    IF_WA_EME_SCHEME_CBCS = 2
};
int if_wa_eme_sync_key_systems(void);
int if_wa_eme_set_backend(void *platform_host, void *device, void *host, void *storage, bool allow_wrapped_chinadrm);
int if_wa_eme_register_key_system(const char *name, int kind, bool available, bool persistent, bool distinctive, const char *robustness_csv);
int if_wa_eme_register_key_system_ex(const char *name, const char *alias, int kind, bool available, bool persistent, bool distinctive, const char *robustness_csv, uint32_t init_data_types, uint32_t session_types, uint32_t schemes, int max_robustness, int hdcp_max);
int if_wa_eme_unregister_key_system(const char *name);
int if_wa_eme_key_systems_json(char **out);
int if_wa_eme_systems_snapshot_json(char **out, uint64_t *revision);
uint64_t if_wa_eme_key_systems_revision(void);
int if_wa_eme_set_systems_changed_callback(IllcaWaEmeSystemsChangedFn callback, void *ctx);
int if_wa_eme_platform_candidates_json(char **out);
int if_wa_eme_request_access(const char *key_system, const char *configs_json, char **out_config);
IllcaWaEmeKeys *if_wa_eme_create_keys(const char *key_system);
void if_wa_eme_keys_destroy(IllcaWaEmeKeys *keys);
bool if_wa_eme_set_server_certificate(IllcaWaEmeKeys *keys, const uint8_t *cert, size_t len);
int if_wa_eme_get_status_for_policy(IllcaWaEmeKeys *keys, const char *min_hdcp_version, char **out_status);
IllcaWaEmeSession *if_wa_eme_create_session(IllcaWaEmeKeys *keys, const char *session_type);
int if_wa_eme_session_id(const IllcaWaEmeSession *session, char **out);
int if_wa_eme_session_generate_request(IllcaWaEmeSession *session, const char *init_data_type, const uint8_t *init_data, size_t init_len, char **out_message);
int if_wa_eme_session_generate_request_ex(IllcaWaEmeSession *session, const char *init_data_type, const uint8_t *init_data, size_t init_len, uint8_t **out_message, size_t *out_len, int *out_message_type);
int if_wa_eme_session_load_ex(IllcaWaEmeSession *session, const char *session_id, uint8_t **out_message, size_t *out_len, int *out_message_type);
int if_wa_eme_session_update(IllcaWaEmeSession *session, const uint8_t *response, size_t response_len);
int if_wa_eme_session_key_statuses(const IllcaWaEmeSession *session, char **out);
int if_wa_eme_session_drain_events(IllcaWaEmeSession *session, char **out);
int if_wa_eme_session_close(IllcaWaEmeSession *session);
int if_wa_eme_session_remove(IllcaWaEmeSession *session, char **out_message);
int if_wa_eme_session_remove_ex(IllcaWaEmeSession *session, uint8_t **out_message, size_t *out_len, int *out_message_type);
int64_t if_wa_eme_session_expiration(const IllcaWaEmeSession *session);
int if_wa_eme_decrypt_sample(IllcaWaEmeSession *session, const uint8_t *kid, size_t kid_len, const uint8_t *iv, size_t iv_len, const uint8_t *data, size_t data_len, size_t pattern_crypt_blocks, size_t pattern_skip_blocks, uint8_t *out);
int if_wa_eme_set_issuers(const IllcaDrmIssuerKey *issuers, size_t issuer_count, uint32_t min_key_epoch);
int if_wa_eme_set_issuers_v3(const IllcaDrmIssuerKeyV3 *issuers, size_t issuer_count, uint32_t min_key_epoch);
int if_wa_eme_apply_trust_list(int root_sig_alg, const uint8_t *root_public_key, size_t root_public_key_len, const uint8_t *blob, size_t blob_len, uint64_t now, uint64_t min_generation, IllcaDrmTrustListInfo *info_out);
int if_wa_eme_decrypt_plan(const char *key_system, uint32_t scheme, int *out_plan, bool *out_can_read_plaintext, bool *out_requires_secure_decoder);

int if_wa_idb_connection_register(IllcaWaIdbManager *mgr, const char *name, uint64_t version, uint64_t *out_id);
int if_wa_idb_connection_unregister(IllcaWaIdbManager *mgr, uint64_t id);
size_t if_wa_idb_connection_count(const IllcaWaIdbManager *mgr, const char *name);
IllcaWaIdbDatabase *if_wa_idb_open_ex(IllcaWaIdbManager *mgr, const char *name, uint64_t version, int *out_state, uint64_t *out_old_version);
int if_wa_idb_delete_ex(IllcaWaIdbManager *mgr, const char *name, int *out_state);
int if_wa_idb_snapshot_export(IllcaWaIdbManager *mgr, const char *name, char **out);
int if_wa_idb_snapshot_import(IllcaWaIdbManager *mgr, const char *json);
int if_wa_idb_snapshot_list(IllcaWaIdbManager *mgr, char **out);
int if_wa_idb_structured_clone_validate(const char *encoded_json);
int if_ea_sessions_set_devices(IllcaEaExtContext *ctx, const char *devices_json);

#ifdef __cplusplus
}
#endif

#endif
