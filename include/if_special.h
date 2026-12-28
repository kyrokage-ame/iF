#ifndef IF_SPECIAL_H
#define IF_SPECIAL_H
#include <stddef.h>
#include <stdint.h>
#include <stdbool.h>
#ifdef __cplusplus
extern "C" {
#endif
typedef struct { unsigned char *data; size_t len; size_t cap; } IllcaSpecialBuf;

int if_scheme_classify(const char *url);
const char *if_scheme_name(int id);
bool if_scheme_is_navigable(const char *url);
int if_data_url_parse(const char *url, IllcaSpecialBuf *mime_out, IllcaSpecialBuf *body_out);
int if_data_url_encode(const char *mime, const unsigned char *data, size_t len, IllcaSpecialBuf *out);
int if_blob_create(const char *origin, const char *mime, const unsigned char *data, size_t len, IllcaSpecialBuf *out_url);
int if_blob_resolve(const char *url, IllcaSpecialBuf *mime_out, IllcaSpecialBuf *body_out);
int if_blob_revoke(const char *url);
size_t if_blob_count(void);
void if_blob_clear(void);
const char *if_mime_for_path(const char *path);
int if_file_url_read(const char *url, IllcaSpecialBuf *mime_out, IllcaSpecialBuf *body_out);
int if_about_page(const char *url, IllcaSpecialBuf *out_html);
int if_view_source_wrap(const char *source_url, const unsigned char *source, size_t len, IllcaSpecialBuf *out_html);
int if_view_source_inner(const char *url, IllcaSpecialBuf *out);
int if_download_sanitize_filename(const char *name, IllcaSpecialBuf *out);
int if_download_add(const char *url, const char *dest_dir, const char *suggested_name, int *out_id);
int if_download_add_ex(const char *url, const char *dest_dir, const char *suggested_name, int tor_context, int *out_id);
uint64_t if_download_version(void);
int if_download_is_dangerous(int id);
int if_download_accept_danger(int id);
int if_download_run(int id, char *err, size_t errcap);
int if_download_pause(int id);
int if_download_resume(int id);
int if_download_cancel(int id);
int if_download_erase(int id, bool delete_file);
#ifndef IF_H
int if_download_info(int id, IllcaSpecialBuf *out_json);
int if_download_list(IllcaSpecialBuf *out_json);
#endif
size_t if_download_count(void);
void if_download_clear_finished(void);
int if_reader_extract(const unsigned char *html, size_t len, const char *base_url, IllcaSpecialBuf *out_html, IllcaSpecialBuf *out_title);
bool if_reader_is_readable(const unsigned char *html, size_t len);
int if_print_text_to_pdf(const char *title, const unsigned char *text, size_t len, IllcaSpecialBuf *out_pdf);
int if_print_html_to_pdf(const unsigned char *html, size_t len, const char *title, IllcaSpecialBuf *out_pdf);

int if_ftp_parse_url(const char *url, IllcaSpecialBuf *out_json);
int if_ftp_parse_listing(const unsigned char *text, size_t len, IllcaSpecialBuf *out_json);
int if_ftp_fetch(const char *url, IllcaSpecialBuf *mime_out, IllcaSpecialBuf *body_out, char *err, size_t errcap);
int if_ftp_list(const char *url, IllcaSpecialBuf *out_json, char *err, size_t errcap);
int if_ftp_download(const char *url, const char *dest_path, bool resume_flag, char *err, size_t errcap);
int if_ftp_upload(const char *url, const unsigned char *data, size_t len, char *err, size_t errcap);
int if_ftp_size(const char *url, int64_t *out_size, char *err, size_t errcap);

typedef struct IllcaPdf IllcaPdf;
int if_pdf_open(const unsigned char *data, size_t len, const char *password, IllcaPdf **out, char *err, size_t errcap);
int if_pdf_open_file(const char *path, const char *password, IllcaPdf **out, char *err, size_t errcap);
void if_pdf_close(IllcaPdf *doc);
int if_pdf_page_count(const IllcaPdf *doc);
bool if_pdf_is_encrypted(const IllcaPdf *doc);
bool if_pdf_is_unlocked(const IllcaPdf *doc);
int if_pdf_page_size(IllcaPdf *doc, int page_index, double *out_w, double *out_h, int *out_rotate);
int if_pdf_info_json(IllcaPdf *doc, IllcaSpecialBuf *out_json);
int if_pdf_outline_json(IllcaPdf *doc, IllcaSpecialBuf *out_json);
int if_pdf_links_json(IllcaPdf *doc, int page_index, IllcaSpecialBuf *out_json);
int if_pdf_form_fields_json(IllcaPdf *doc, IllcaSpecialBuf *out_json);
int if_pdf_set_field(IllcaPdf *doc, const char *field_name, const char *value, IllcaSpecialBuf *out_pdf);
int if_pdf_page_text(IllcaPdf *doc, int page_index, IllcaSpecialBuf *out_text);
int if_pdf_page_text_items_json(IllcaPdf *doc, int page_index, IllcaSpecialBuf *out_json);
int if_pdf_all_text(IllcaPdf *doc, IllcaSpecialBuf *out_text);
int if_pdf_render_page(IllcaPdf *doc, int page_index, double scale, unsigned char **out_rgba, int *out_w, int *out_h);
int if_pdf_render_page_png(IllcaPdf *doc, int page_index, double scale, IllcaSpecialBuf *out_png);
int if_pdf_page_html(IllcaPdf *doc, int page_index, IllcaSpecialBuf *out_html);
int if_pdf_annotations_json(IllcaPdf *doc, int page_index, IllcaSpecialBuf *out_json);
int if_pdf_add_text_annotation(IllcaPdf *doc, int page_index, double x1, double y1, double x2, double y2, const char *contents, const char *title, IllcaSpecialBuf *out_pdf);

typedef struct IllcaExtLocales IllcaExtLocales;
IllcaExtLocales *if_ext_locales_open(const char *ext_dir, const char *locale, const char *default_locale);
void if_ext_locales_close(IllcaExtLocales *set);
const char *if_ext_locales_locale(const IllcaExtLocales *set);
int if_ext_locales_get_message(IllcaExtLocales *set, const char *name, const char *substitutions_json, IllcaSpecialBuf *out);
int if_ext_locales_resolve_manifest(IllcaExtLocales *set, const unsigned char *manifest_text, size_t len, IllcaSpecialBuf *out);
int if_ext_locales_all_json(IllcaExtLocales *set, IllcaSpecialBuf *out_json);
int if_ext_capture_register_frame(int tab_id, const char *url, const unsigned char *rgba, int width, int height);
int if_ext_capture_unregister_frame(int tab_id);
int if_ext_capture_visible_tab(int tab_id, const char *format, int quality, IllcaSpecialBuf *out_data_url);
int if_ext_capture_frame_info(int tab_id, IllcaSpecialBuf *out_json);
int if_ext_package_certs_der(const char *path, IllcaSpecialBuf *out_der, size_t *out_count);
int if_ext_package_verify_trust_anchor(const char *path, const unsigned char *anchors_pem, size_t anchors_len, int64_t now_unix, char *err, size_t errcap);
int if_ext_store_download_url(const char *store_url, IllcaSpecialBuf *out_url);
int if_ext_store_install(const char *store_url, const char *dest_dir, bool require_verified, IllcaSpecialBuf *out_json, char *err, size_t errcap);
int if_ext_version_compare(const char *a, const char *b);
int if_ext_update_available(const char *current_version, const unsigned char *update_manifest_text, size_t len, IllcaSpecialBuf *out_json);
int if_ext_content_script_plan(const char *ext_dir, const char *page_url, IllcaSpecialBuf *out_json);
bool if_ext_web_accessible(const char *ext_dir, const char *resource_path, const char *page_url);

int if_tor_sha3_256(const unsigned char *data, size_t len, unsigned char *out);
bool if_tor_ed25519_verify(const unsigned char *pubkey, const unsigned char *msg, size_t msg_len, const unsigned char *sig);
int if_tor_consensus_info(IllcaSpecialBuf *out_json, char *err, size_t errcap);
int if_tor_onion_address_parse(const char *address, unsigned char *out_pubkey);
int if_tor_onion_descriptor_info(const char *address, IllcaSpecialBuf *out_json, char *err, size_t errcap);
const char *if_tor_last_content_type(void);
int if_tor_fetch(const char *url, int *out_status, IllcaSpecialBuf *out_body, char *err, size_t errcap);
int if_tor_check(IllcaSpecialBuf *out_json, char *err, size_t errcap);
#ifdef __cplusplus
}
#endif
#endif
