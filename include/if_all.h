#ifndef IF_ALL_H
#define IF_ALL_H

#include "illca.h"
#include "if_css2.h"
#include "if_drm.h"
#include "if_font.h"
#include "if_graphics.h"
#include "if_i18n.h"
#include "if_image.h"
#include "if_jit2.h"
#include "if_js_vm.h"
#include "if_media.h"
#include "if_memory.h"
#include "if_net2.h"
#include "if_special.h"
#include "if_tls.h"
#include "if_wasm.h"
#include "if_webapi.h"

#ifdef __cplusplus
extern "C" {
#endif

typedef struct AmGpuDevice AmGpuDevice;
typedef struct AmPath2D AmPath2D;
typedef struct AmImageBitmap AmImageBitmap;
typedef struct IllcaQuicConn IllcaQuicConn;
typedef struct IllcaH3Session IllcaH3Session;
typedef struct IllcaQuicSender IllcaQuicSender;
typedef struct IllcaQuicAckTracker IllcaQuicAckTracker;
typedef struct IllcaQuicRecvStream IllcaQuicRecvStream;
typedef struct IllcaQpackEncoder IllcaQpackEncoder;
typedef struct IllcaQpackDecoder IllcaQpackDecoder;
typedef struct IllcaAudioPlayer IllcaAudioPlayer;
typedef struct AmMediaSource AmMediaSource;
typedef struct AmSourceBuffer AmSourceBuffer;
typedef struct AmMseStreamFeeder AmMseStreamFeeder;
typedef struct AmMediaKeys AmMediaKeys;
typedef struct AmMediaKeySession AmMediaKeySession;
typedef struct IllcaWaMseMediaSource IllcaWaMseMediaSource;
typedef struct IllcaWaMseSourceBuffer IllcaWaMseSourceBuffer;
typedef struct IllcaWaIdbCursor IllcaWaIdbCursor;
typedef struct IllcaWsPmdState IllcaWsPmdState;
typedef struct IllcaH2HeaderBlockState IllcaH2HeaderBlockState;
typedef struct IllcaVp8Decoder IllcaVp8Decoder;
typedef struct IllcaVp9Decoder IllcaVp9Decoder;
typedef struct IllcaDomRange IllcaDomRange;
typedef struct IllcaDomSelection IllcaDomSelection;
typedef struct IllcaDomTokenList IllcaDomTokenList;
typedef struct IllcaDomTreeWalker IllcaDomTreeWalker;
typedef struct IllcaDomNodeIterator IllcaDomNodeIterator;
typedef struct IllcaDomCollection IllcaDomCollection;
#ifndef IF_EVENT_DESCRIPTOR_DEFINED
#define IF_EVENT_DESCRIPTOR_DEFINED
typedef struct { char type[32]; IllcaNode *target; IllcaNode *related_target; IllcaNode *submitter; bool bubbles; bool cancelable; bool composed; } IllcaEventDescriptor;
typedef struct { IllcaEventDescriptor *items; size_t len; size_t cap; } IllcaEventDescriptorList;
#endif
typedef struct { bool bubbles; bool cancelable; bool composed; bool default_prevented; bool propagation_stopped; bool immediate_stopped; bool dispatching; bool in_passive_listener; int phase; } IllcaEventState;
typedef struct { int kind; IllcaNode *node; char *name; char *old_value; char *new_value; int namespace_; IllcaDocument *old_doc; IllcaDocument *new_doc; IllcaNode *form; bool disabled; } IllcaReactionOut;
typedef struct { IllcaReactionOut *items; size_t len; size_t cap; } IllcaReactionList;
typedef struct { char *name; char *value; char *filename; uint8_t *data; size_t data_len; char *content_type; } IllcaFormEntryOut;
typedef struct { IllcaFormEntryOut *items; size_t len; size_t cap; } IllcaFormEntryList;
typedef struct { IllcaNode *node; IllcaNode *target; IllcaNode *related_target; int phase; int kind; } IllcaPropagationStep;
typedef struct { IllcaPropagationStep *items; size_t len; size_t cap; } IllcaPropagationPlan;
typedef struct { char *name; char *value; void *file; } IllcaFormValueEntryOut;
typedef struct { int kind; IllcaNode *host; IllcaNode *form; bool disabled; int state_kind; char *state_value; void *state_file; IllcaFormValueEntryOut *state_entries; size_t state_entries_len; } IllcaFormCallbackOut;
typedef struct { IllcaFormCallbackOut *items; size_t len; size_t cap; } IllcaFormCallbackList;
typedef struct { int type; IllcaNode *target; IllcaNodeList added_nodes; IllcaNodeList removed_nodes; IllcaNode *previous_sibling; IllcaNode *next_sibling; char *attribute_name; int attribute_namespace; char *old_value; bool has_old_value; } IllcaMutationRecord;
typedef struct { IllcaMutationRecord *items; size_t len; size_t cap; } IllcaMutationRecordList;
typedef struct { const char *name; const char *value; void *file; } IllcaFormValueEntryIn;
typedef struct { char name[64]; int value; } IllcaPseudoCounter;
typedef struct { int action; IllcaNode *target; IllcaNode *form; bool checked; } IllcaActivationPlan;
typedef struct { bool bubbles; bool cancelable; bool composed; bool known; } IllcaEventDefaults;
typedef struct { bool prevent_scroll; bool focus_visible; } IllcaFocusOptions;
typedef struct { int kind; bool sandbox_scripts; bool sandbox_same_origin; bool sandbox_forms; bool sandbox_popups; bool sandbox_top_navigation; bool loading_lazy; char referrer_policy[64]; } IllcaIframePlan;
typedef struct { int mode; bool delegates_focus; bool clonable; bool serializable; bool manual_assign; } IllcaShadowInfo;
typedef struct { int action; char method[16]; char target[64]; char enctype[64]; bool validation_skipped; IllcaNode *first_invalid; } IllcaFormSubmitPlan;
typedef struct { bool child_list; bool attributes; bool character_data; bool subtree; bool attribute_old_value; bool character_data_old_value; const char *const *attribute_filter; size_t attribute_filter_len; } IllcaMutationOptions;
typedef struct { int profile; int sample_rate; int channels; size_t frame_length; size_t header_length; int num_raw_blocks; bool protection_absent; size_t frame_count; size_t total_bytes; } IllcaAacInfo;
typedef struct { int version; int channels; int pre_skip; int input_sample_rate; int output_gain_q8; int mapping_family; int stream_count; int coupled_count; size_t packet_count; size_t total_bytes; uint64_t last_granule; } IllcaOpusInfo;
typedef struct { int config; int mode; int bandwidth; int frame_duration_us; int channels; int frame_count; size_t frame_sizes[48]; size_t packet_length; size_t header_length; } IllcaOpusPacket;
typedef struct { int config; int mode; int bandwidth; int channels; int frame_duration_us; int frame_samples_48k; int frame_count; int total_samples_48k; int silk_sample_rate; int silk_frames_per_opus_frame; int silk_subframes_per_silk_frame; int celt_end_band; int celt_lm; size_t header_length; size_t packet_length; } IllcaOpusFramePlan;
typedef struct { int config; int mode; int bandwidth; int channels; int frame_duration_us; int silk_frames; int vad_flags[6]; int lbrr_flags[2]; int tell_bits; size_t frame_length; } IllcaOpusSilkHeader;
typedef struct { int kind; uint8_t key[32]; size_t key_len; uint8_t iv[12]; uint8_t hp_key[32]; size_t hp_key_len; } IllcaQuicKeys;
typedef struct { uint64_t cwnd; uint64_t ssthresh; uint64_t bytes_in_flight; uint64_t smoothed_rtt_us; uint64_t rttvar_us; uint64_t min_rtt_us; uint64_t latest_rtt_us; uint64_t pto_us; uint64_t pacing_rate_bytes_per_sec; int64_t largest_acked; uint64_t acked_packets; uint64_t lost_packets; uint64_t acked_bytes; uint64_t lost_bytes; bool in_recovery; } IllcaQuicSenderStats;
typedef struct { int count; int selected; int page_size; int page_start; uint8_t items[16][128]; size_t lens[16]; } IllcaImeCandidates;
typedef struct { bool present; int width_kind; float width; int height_kind; float height; float initial_scale; float minimum_scale; float maximum_scale; int user_scalable; int viewport_fit; } IllcaViewportMeta;
typedef struct { float layout_width; float layout_height; float scale; float minimum_scale; float maximum_scale; bool user_scalable; float device_width; float device_height; float device_pixel_ratio; } IllcaLayoutViewport;
typedef struct { int type; float x; float y; float dx; float dy; float scale; float velocity_x; float velocity_y; int pointer_count; int64_t timestamp_ms; } IllcaTouchEvent;
typedef struct { bool enabled; bool client_no_context_takeover; bool server_no_context_takeover; uint8_t client_max_window_bits; uint8_t server_max_window_bits; } IllcaWsPmdParams;
typedef struct { uint32_t feature_type; uint32_t setting_count; uint32_t flags; uint32_t name_id; } IllcaAatFeature;
typedef struct { uint32_t glyph_id; uint32_t cluster; uint32_t mask; float x_advance; float y_advance; float x_offset; float y_offset; float attach_dx; int32_t attach; uint16_t lig_comp; uint16_t lig_id; } IllcaOtGlyph;
typedef struct { uint32_t tag; uint32_t name_id; uint32_t ordering; } IllcaStatAxis;
typedef struct { uint32_t axis_index; uint32_t flags; uint32_t name_id; uint32_t format; float value; float range_min; float range_max; float linked_value; } IllcaStatValue;
typedef struct { float bold_strength; float oblique_deg; float small_caps_scale; bool needs_bold; bool needs_oblique; bool needs_small_caps; } IllcaSynthesisPlan;
typedef struct { uint32_t tag; float min_value; float default_value; float max_value; uint32_t flags; uint32_t name_id; float current_value; float normalized; } IllcaVarAxis;
typedef struct { float advance_y; float top_side_bearing; float origin_y; float ascender; float descender; float line_gap; } IllcaVerticalMetrics;
typedef struct { int (*eval_fn)(void *ud, const char *arg1, IllcaBuf *out); int (*dom_fn)(void *ud, IllcaBuf *out); int (*navigate_fn)(void *ud, const char *arg1); void *ud; } IllcaDevToolsHost;
typedef struct { int (*reload_fn)(void *ud, bool arg1); int (*input_fn)(void *ud, const char *arg1, const char *arg2); int (*gc_fn)(void *ud); int (*style_fn)(void *ud, int arg1, IllcaBuf *out); int (*screenshot_fn)(void *ud, const char *arg1, int arg2, IllcaBuf *out); void *ud; } IllcaDevToolsHost2;
typedef struct { int obu_type; bool extension_flag; bool has_size_field; int temporal_id; int spatial_id; size_t payload_len; size_t header_len; int seq_profile; bool still_picture; bool reduced_still_picture_header; int max_frame_width; int max_frame_height; int frame_type; bool show_frame; bool showable_frame; } IllcaAv1Info;
typedef struct { bool keyframe; int profile; bool show_frame; bool error_resilient; int width; int height; int render_width; int render_height; int bit_depth; int color_space; int subsampling_x; int subsampling_y; int frame_context_idx; int refresh_frame_flags; bool intra_only; int reset_frame_context; size_t header_bytes; size_t uncompressed_bytes; } IllcaVp9Info;
typedef struct { int version; int key_system; uint8_t system_id[16]; size_t kid_count; size_t data_offset; size_t data_len; } IllcaPsshInfo;
typedef struct { int width; int height; int y_stride; int uv_stride; bool keyframe; bool show_frame; } IllcaVp8DecodeInfo;
typedef struct { float width; float actual_left; float actual_right; float font_ascent; float font_descent; float actual_ascent; float actual_descent; float em_height_ascent; float em_height_descent; float hanging_baseline; float alphabetic_baseline; float ideographic_baseline; } IllcaTextMetrics;
typedef struct { size_t live_objects; uint64_t collections; uint64_t reclaimed; size_t threshold; size_t arena_bytes; size_t interned_strings; size_t host_roots; } IllcaJsGcStats;
typedef struct { float extra_per_space; float extra_per_cluster; uint32_t space_count; uint32_t cluster_count; uint32_t kashida_count; float total_extra; } IllcaJustifyPlan;
typedef struct { float offset; float letter_spacing; float overhang_left; float overhang_right; float total_width; } IllcaRubyPlan;
typedef struct { uint32_t glyph_id; uint32_t cluster; int font_index; uint32_t codepoint; float advance_y; int orientation; bool substituted; } IllcaVerticalGlyph;
typedef struct { size_t live_objects; size_t live_bytes; size_t threshold; size_t hard_cap; uint64_t collections; uint64_t freed_objects; uint64_t freed_bytes; } AmWasmGcStats;
typedef int (*IllcaEaUiFn)(void *ud, const char *arg1, const char *arg2, char **out);
typedef int (*IllcaCaptureProviderFn)(int tab_id, void *ctx);
typedef void (*IllcaMutationCallback)(void *ud, IllcaMutationRecordList *records);
typedef int (*IllcaQuicUdpHandlerFn)(void *ctx, IllcaH3Session *session, uint64_t stream_id, IllcaNet2OwnedHeader *headers, size_t header_count, uint8_t *body, size_t body_len);
typedef int (*IllcaH3HeadersFn)(void *ctx, uint64_t stream_id, const IllcaNet2OwnedHeader *headers, size_t header_count);
typedef int (*IllcaH3DataFn)(void *ctx, uint64_t stream_id, const uint8_t *data, size_t len);

/* a11y.zig */
int if_a11y_cell_headers_json(const IllcaNode *cell, IllcaBuf *out);
int if_a11y_current_state(const IllcaNode *node);
int if_a11y_dump_tree(const IllcaNode *root, IllcaBuf *out);
int if_a11y_heading_outline_json(const IllcaNode *root, IllcaBuf *out);
bool if_a11y_is_live_region(const IllcaNode *node);
int if_a11y_landmarks_json(const IllcaNode *root, IllcaBuf *out);
int if_a11y_live_politeness(const IllcaNode *node);

/* audio.zig */
int if_aac_next_adts_frame(const uint8_t *data, size_t len, size_t offset, size_t *frame_offset, IllcaAacInfo *info);
int if_aac_parse_adts(const uint8_t *data, size_t len, IllcaAacInfo *info);
int if_aac_parse_mp4(const uint8_t *data, size_t len, IllcaAacInfo *info);
int if_audio_decode_any(const uint8_t *data, size_t len, IllcaPcm *out, int *format_out, uint8_t *err, size_t errcap);
int if_audio_decode_slice_any(const uint8_t *data, size_t len, double start_s, double duration_s, IllcaPcm *out, int *format_out, char *err, size_t errcap);
void if_audio_player_free(IllcaAudioPlayer *player);
int if_audio_player_load(IllcaAudioPlayer *player, const uint8_t *data, size_t len, uint8_t *err, size_t errcap);
IllcaAudioPlayer * if_audio_player_new();
void if_audio_player_pause(IllcaAudioPlayer *player);
void if_audio_player_play(IllcaAudioPlayer *player);
size_t if_audio_player_render(IllcaAudioPlayer *player, float *out, size_t frames, int out_channels, int out_rate);
void if_audio_player_seek(IllcaAudioPlayer *player, double seconds);
void if_audio_player_set_loop(IllcaAudioPlayer *player, bool loop);
int if_audio_player_set_pcm(IllcaAudioPlayer *player, const IllcaPcm *pcm);
void if_audio_player_set_rate(IllcaAudioPlayer *player, double rate);
void if_audio_player_set_volume(IllcaAudioPlayer *player, float volume);
int if_audio_player_state(const IllcaAudioPlayer *player, bool *playing, bool *ended, double *position_seconds, double *duration_seconds, int *channels, int *sample_rate);
void if_audio_player_stop(IllcaAudioPlayer *player);
int if_opus_parse_ogg(const uint8_t *data, size_t len, IllcaOpusInfo *info);
int if_opus_parse_packet(const uint8_t *data, size_t len, IllcaOpusPacket *packet);
int if_opus_frame_plan(const uint8_t *data, size_t len, IllcaOpusFramePlan *out);
int if_opus_silk_header(const uint8_t *data, size_t len, size_t frame_index, IllcaOpusSilkHeader *out);
int if_opus_silk_nlsf_to_lpc(const float *nlsf, size_t order, float *lpc);
int if_opus_silk_icdf_decode(const uint8_t *data, size_t len, const uint8_t *icdf, size_t n, int *out_symbol, int *out_tell_bits);
int if_opus_silk_side_info_decode(const uint8_t *data, size_t len, const uint8_t *tables, const size_t *table_offsets, const size_t *table_counts, size_t table_count, int *out_symbols, int *out_tell_bits);
int if_opus_silk_excitation(const int32_t *pulses, size_t count, uint32_t *seed, bool voiced, float *out);
int if_opus_silk_upsample(const float *src, size_t count, size_t factor, float *out, size_t out_cap, size_t *out_count);
int if_opus_hybrid_mix(const float *silk, const float *celt, size_t count, float silk_gain, float celt_gain, float *out);
int if_opus_silk_lpc_synthesize(const float *lpc, size_t order, const float *excitation, float gain, float *state, float *out, size_t count);
int if_opus_silk_ltp_synthesize(const float *history, size_t history_len, size_t pitch_lag, const float *taps, const float *excitation, float *out, size_t count);
int if_opus_silk_pulse_sign_decode(const uint8_t *data, size_t len, const int32_t *magnitudes, size_t count, int sign_logp, int32_t *out_pulses, int *out_tell_bits);
int if_opus_silk_synthesize_frame(const int32_t *pulses, size_t count, uint32_t *seed, bool voiced, size_t pitch_lag, const float *ltp_taps, const float *history, size_t history_len, const float *lpc, size_t order, float gain, float *lpc_state, size_t upsample_factor, float *out, size_t out_cap, size_t *out_count);
int if_opus_silk_shell_decode(const uint8_t *data, size_t len, int total_pulses, size_t count, const uint8_t *tables, const size_t *table_offsets, const size_t *table_counts, size_t table_count, int sign_logp, int32_t *out_pulses, int *out_tell_bits);
int if_opus_silk_nlsf_reconstruct(const float *codebook, const int *residuals, int residual_center, size_t order, float step, float min_spacing, float *out_nlsf, float *out_lpc);
int if_opus_silk_pitch_lag_range(int fs_khz, int *out_min_lag, int *out_max_lag);
int if_opus_silk_gain_from_index(int gain_index, float *out_gain);
int if_opus_hybrid_synthesize_frame(const int32_t *pulses, size_t count, uint32_t *seed, bool voiced, size_t pitch_lag, const float *ltp_taps, const float *history, size_t history_len, const float *lpc, size_t order, float gain, float *lpc_state, size_t upsample_factor, const float *celt, float silk_gain, float celt_gain, float *out, size_t out_cap, size_t *out_count);
int if_opus_silk_params_decode(const uint8_t *data, size_t len, const uint8_t *gain_icdf, size_t gain_n, const uint8_t *nlsf_icdf, size_t nlsf_n, const uint8_t *residual_icdf, size_t residual_n, const uint8_t *pitch_icdf, size_t pitch_n, const uint8_t *ltp_icdf, size_t ltp_n, const float *codebooks, size_t codebook_count, const float *ltp_codebook, size_t ltp_count, size_t order, int residual_center, float step, float min_spacing, int fs_khz, float *out_gain, int *out_gain_index, float *out_nlsf, float *out_lpc, int *out_pitch_lag, bool *out_voiced, float *out_ltp_taps, int *out_tell_bits);
int if_opus_silk_frame_decode(const uint8_t *data, size_t len, const uint8_t *gain_icdf, size_t gain_n, const uint8_t *nlsf_icdf, size_t nlsf_n, const uint8_t *residual_icdf, size_t residual_n, const uint8_t *pitch_icdf, size_t pitch_n, const uint8_t *ltp_icdf, size_t ltp_n, const float *codebooks, size_t codebook_count, const float *ltp_codebook, size_t ltp_count, size_t order, int residual_center, float step, float min_spacing, int fs_khz, int total_pulses, size_t pulse_count, const uint8_t *shell_tables, const size_t *shell_offsets, const size_t *shell_counts, size_t shell_table_count, int sign_logp, uint32_t *seed, const float *history, size_t history_len, float *lpc_state, size_t upsample_factor, float *out_pcm, size_t out_cap, size_t *out_count, bool *out_voiced, int *out_pitch_lag, int *out_tell_bits);
int if_opus_hybrid_frame_decode(const uint8_t *data, size_t len, const uint8_t *gain_icdf, size_t gain_n, const uint8_t *nlsf_icdf, size_t nlsf_n, const uint8_t *residual_icdf, size_t residual_n, const uint8_t *pitch_icdf, size_t pitch_n, const uint8_t *ltp_icdf, size_t ltp_n, const float *codebooks, size_t codebook_count, const float *ltp_codebook, size_t ltp_count, size_t order, int residual_center, float step, float min_spacing, int fs_khz, int total_pulses, size_t pulse_count, const uint8_t *shell_tables, const size_t *shell_offsets, const size_t *shell_counts, size_t shell_table_count, int sign_logp, uint32_t *seed, const float *history, size_t history_len, float *lpc_state, size_t upsample_factor, const float *celt, float silk_gain, float celt_gain, float *out_pcm, size_t out_cap, size_t *out_count, bool *out_voiced, int *out_pitch_lag, int *out_tell_bits);
int if_opus_silk_prior_icdf(int kind, uint8_t *table, size_t cap, size_t *out_n);
int if_opus_silk_pitch_contour(int lag, int contour, int subframe, int fs_khz, int *out_lag);
int if_opus_silk_stereo_mix(const float *mid, const float *side, size_t count, float mid_gain, float side_gain, float *out_left, float *out_right);
int if_opus_silk_prior_frame_decode(const uint8_t *data, size_t len, int fs_khz, int total_pulses, size_t pulse_count, uint32_t *seed, const float *history, size_t history_len, float *lpc_state, size_t upsample_factor, float *out_pcm, size_t out_cap, size_t *out_count, bool *out_voiced, int *out_pitch_lag, int *out_tell_bits);
int if_opus_hybrid_prior_frame_decode(const uint8_t *data, size_t len, int fs_khz, int total_pulses, size_t pulse_count, uint32_t *seed, const float *history, size_t history_len, float *lpc_state, size_t upsample_factor, const float *celt, float silk_gain, float celt_gain, float *out_pcm, size_t out_cap, size_t *out_count, bool *out_voiced, int *out_pitch_lag, int *out_tell_bits);
int if_opus_silk_stereo_prior_frame_decode(const uint8_t *mid_data, size_t mid_len, const uint8_t *side_data, size_t side_len, int fs_khz, int total_pulses, size_t pulse_count, uint32_t *seed_mid, uint32_t *seed_side, const float *history, size_t history_len, float *lpc_state_mid, float *lpc_state_side, size_t upsample_factor, float mid_gain, float side_gain, float *out_left, float *out_right, size_t out_cap, size_t *out_count, bool *out_voiced, int *out_pitch_lag, int *out_tell_bits);
int if_opus_hybrid_stereo_prior_frame_decode(const uint8_t *mid_data, size_t mid_len, const uint8_t *side_data, size_t side_len, int fs_khz, int total_pulses, size_t pulse_count, uint32_t *seed_mid, uint32_t *seed_side, const float *history, size_t history_len, float *lpc_state_mid, float *lpc_state_side, size_t upsample_factor, float mid_gain, float side_gain, const float *celt_left, const float *celt_right, float silk_gain, float celt_gain, float *out_left, float *out_right, size_t out_cap, size_t *out_count, bool *out_voiced, int *out_pitch_lag, int *out_tell_bits);
int if_opus_silk_prior_packet_decode(const uint8_t *data, size_t len, int total_pulses, size_t pulse_count, uint32_t *seed, const float *history, size_t history_len, float *lpc_state, size_t upsample_factor, float *out_pcm, size_t out_cap, size_t *out_count, bool *out_voiced, int *out_pitch_lag, int *out_tell_bits, int *out_mode, int *out_fs_khz);
int if_vorbis_decode_ogg(const uint8_t *data, size_t len, IllcaPcm *out, IllcaVorbisInfo *info_out, uint8_t *err, size_t errcap);

/* base.zig */
int if_base64_decode(const uint8_t *input, size_t len, IllcaBuf *out);
int if_base64_encode(const uint8_t *input, size_t len, bool url_safe, bool padding, IllcaBuf *out);
uint32_t if_crc32(const uint8_t *input, size_t len, uint32_t initial);
int if_percent_decode(const uint8_t *input, size_t len, bool plus_as_space, IllcaBuf *out);
int if_percent_encode(const uint8_t *input, size_t len, bool component, IllcaBuf *out);
int if_semver_compare(const char *a, const char *b);
bool if_semver_satisfies(const char *version, const char *range);
int if_uuid_generate(uint8_t *out, size_t out_cap);
int if_uuid_parse(const char *text, uint8_t *out_bytes);

/* canvas.zig */
int if_canvas_clip_path2d(AmCanvas *cv, const AmPath2D *p, int rule);
int if_canvas_create_image_data(int w, int h, uint8_t **out);
int if_canvas_draw_image_bitmap(AmCanvas *cv, const AmImageBitmap *bmp, float sx, float sy, float sww, float shh, float dx, float dy, float dw, float dh);
int if_canvas_encode_bmp(const AmCanvas *cv, uint8_t **out, size_t *out_len);
int if_canvas_encode_png(const AmCanvas *cv, uint8_t **out, size_t *out_len);
int if_canvas_fill_path2d(AmCanvas *cv, const AmPath2D *p, int rule);
int if_canvas_fill_text_max(AmCanvas *cv, const char *text, float x, float y, float max_width);
bool if_canvas_is_point_in_path2d(AmCanvas *cv, const AmPath2D *p, float x, float y, int rule);
bool if_canvas_is_point_in_stroke_path2d(AmCanvas *cv, const AmPath2D *p, float x, float y);
int if_canvas_measure_text_metrics(const AmCanvas *cv, const char *text, IllcaTextMetrics *out);
void if_canvas_reset(AmCanvas *cv);
void if_canvas_round_rect_radii(AmCanvas *cv, float x, float y, float w, float h, float tl, float tr, float br, float bl);
void if_canvas_set_context_attributes(AmCanvas *cv, bool alpha, bool will_read_frequently);
void if_canvas_set_direction(AmCanvas *cv, int direction);
int if_canvas_set_filter(AmCanvas *cv, const char *filter);
void if_canvas_set_filter_values(AmCanvas *cv, float blur, float brightness, float contrast, float grayscale, float sepia, float invert_amt, float opacity, float saturate, float hue_deg);
void if_canvas_set_image_smoothing(AmCanvas *cv, bool enabled, int quality);
void if_canvas_set_letter_spacing(AmCanvas *cv, float spacing);
void if_canvas_set_shadow(AmCanvas *cv, uint32_t color, float blur, float offset_x, float offset_y);
void if_canvas_set_text_baseline(AmCanvas *cv, int baseline);
void if_canvas_set_word_spacing(AmCanvas *cv, float spacing);
int if_canvas_stroke_path2d(AmCanvas *cv, const AmPath2D *p);
int if_canvas_to_data_url_png(const AmCanvas *cv, char **out);
AmImageBitmap * if_canvas_transfer_to_image_bitmap(AmCanvas *cv);
AmGradient * if_gradient_conic(float start_angle, float x, float y);
void if_image_bitmap_close(AmImageBitmap *bmp);
void if_image_bitmap_destroy(AmImageBitmap *bmp);
AmImageBitmap * if_image_bitmap_from_canvas(const AmCanvas *cv);
int if_image_bitmap_height(const AmImageBitmap *bmp);
AmImageBitmap * if_image_bitmap_new(const uint32_t *pixels, int w, int h);
int if_image_bitmap_width(const AmImageBitmap *bmp);
AmCanvas * if_offscreen_canvas_new(int width, int height);
int if_path2d_add_path(AmPath2D *dst, const AmPath2D *src, float a, float b, float cc, float d, float e, float f);
void if_path2d_arc(AmPath2D *p, float x, float y, float radius, float start, float end, bool anticlockwise);
void if_path2d_bezier_curve_to(AmPath2D *p, float cp1x, float cp1y, float cp2x, float cp2y, float x, float y);
void if_path2d_close_path(AmPath2D *p);
void if_path2d_destroy(AmPath2D *p);
void if_path2d_ellipse(AmPath2D *p, float x, float y, float rx, float ry, float rotation, float start, float end, bool anticlockwise);
void if_path2d_line_to(AmPath2D *p, float x, float y);
void if_path2d_move_to(AmPath2D *p, float x, float y);
AmPath2D * if_path2d_new();
void if_path2d_quadratic_curve_to(AmPath2D *p, float cpx, float cpy, float x, float y);
void if_path2d_rect(AmPath2D *p, float x, float y, float w, float h);
void if_path2d_round_rect(AmPath2D *p, float x, float y, float w, float h, float radius);
void if_pattern_set_transform(AmPattern *p, float a, float b, float cc, float d, float e, float f);

/* compositor.zig */
int if_compositor_gpu_backend(const AmCompositor *comp);
void if_compositor_set_device_pixel_ratio(AmCompositor *comp, float ratio);
void if_compositor_set_gpu_backend(AmCompositor *comp, int backend);
void if_compositor_stats(const AmCompositor *comp, size_t *frames, size_t *gpu_frames, size_t *software_frames);
int if_compositor_tick(AmCompositor *comp, float dt);
void if_layer_animate(AmLayer *layer, float duration, int easing, float to_opacity, float to_x, float to_y);
int if_layer_insert_child(AmLayer *parent, AmLayer *child, size_t index);
void if_layer_set_backdrop_blur(AmLayer *layer, float blur);
void if_layer_set_blend_mode(AmLayer *layer, int mode);
void if_layer_set_corner_radius(AmLayer *layer, float radius);
void if_layer_set_filter(AmLayer *layer, float blur, float brightness, float contrast, float grayscale, float opacity, float saturate);
void if_layer_set_isolation(AmLayer *layer, bool isolation);
void if_layer_set_mask(AmLayer *layer, AmLayer *mask, int mode);
void if_layer_set_promoted(AmLayer *layer, bool promoted);
void if_layer_set_scroll(AmLayer *layer, float x, float y);
void if_layer_set_texture_id(AmLayer *layer, unsigned int texture_id);
void if_layer_set_transform_origin(AmLayer *layer, float x, float y);
void if_layer_set_z_index(AmLayer *layer, int z);
bool if_layer_texture_dirty(const AmLayer *layer);
unsigned int if_layer_texture_id(const AmLayer *layer);

/* compress.zig */
int if_brotli_decompress(const uint8_t *data, size_t len, uint8_t **out_ptr, size_t *out_len);
int if_brotli_decompress_into(const uint8_t *data, size_t len, uint8_t *out_buf, size_t out_cap);
int if_zstd_decompress(const uint8_t *data, size_t len, uint8_t **out_ptr, size_t *out_len);
int if_zstd_decompress_into(const uint8_t *data, size_t len, uint8_t *out_buf, size_t out_cap);

/* crypto.zig */
int if_aes_cbc_decrypt(const uint8_t *key, size_t key_len, const uint8_t *iv, const uint8_t *input, uint8_t *out, size_t len);
int if_aes_cbc_encrypt(const uint8_t *key, size_t key_len, const uint8_t *iv, const uint8_t *input, uint8_t *out, size_t len);
int if_aes_decrypt_block(const uint8_t *key, size_t key_len, const uint8_t *input, uint8_t *out);
int if_hpke_derive_key_pair(const uint8_t *ikm, size_t ikm_len, uint8_t *sk_out, uint8_t *pk_out);
int if_hpke_open_base(int aead_id, const uint8_t *sk_r, const uint8_t *enc, const uint8_t *info, size_t info_len, const uint8_t *aad, size_t aad_len, const uint8_t *ct, size_t ct_len, uint8_t *plain_out);
int if_hpke_seal_base(int aead_id, const uint8_t *pk_r, const uint8_t *info, size_t info_len, const uint8_t *aad, size_t aad_len, const uint8_t *plain, size_t plain_len, uint8_t *enc_out, uint8_t *ct_out);
int if_md5(const uint8_t *data, size_t len, uint8_t *out);
int if_sha1(const uint8_t *data, size_t len, uint8_t *out);

/* css.zig */
bool if_css_computed_value(const IllcaNode *node, const char *property, uint8_t *buf, size_t buf_len);

/* encoding.zig */
int if_enc_count(void);
bool if_enc_is_supported(int enc);

/* ext.zig */
int if_ext_install_package(const char *path, const char *dest_dir, bool require_verified, IllcaBuf *out);
int if_ext_package_extract(const char *path, const char *dest_dir, IllcaExtManifest **out_manifest);
int if_ext_package_info(const char *path, IllcaBuf *out);
int if_ext_package_verify(const char *path);
int if_ext_store_classify(const char *url);
int if_ext_update_manifest_parse(const uint8_t *text, size_t len, IllcaBuf *out);

/* http2.zig */
void if_h2_header_block_destroy(IllcaH2HeaderBlockState *state);
int if_h2_header_block_feed(IllcaH2HeaderBlockState *state, uint8_t frame_type, uint8_t flags, uint32_t stream_id, const uint8_t *payload, size_t payload_len, const uint8_t **out_block, size_t *out_len, uint32_t *out_stream_id, bool *out_end_stream, uint32_t *out_promised_id);
IllcaH2HeaderBlockState * if_h2_header_block_new(size_t max_block);

/* idna.zig */
bool if_idna_is_valid_host(const char *host);
int if_idna_process_label(const uint8_t *utf8, size_t len, bool transitional, IllcaBuf *out);
bool if_idna_validate_label(const uint8_t *utf8, size_t len);
int if_unicode_nfc(const uint8_t *utf8, size_t len, IllcaBuf *out);

/* input.zig */
void if_ime_candidates_init(IllcaImeCandidates *candidates);
int if_ime_candidates_move(IllcaImeCandidates *candidates, int delta);
int if_ime_candidates_selected(const IllcaImeCandidates *candidates, IllcaBuf *out);
int if_ime_candidates_set(IllcaImeCandidates *candidates, const char *csv);
const char *if_input_code_name(int key_code);
uint32_t if_input_compose_dead_key(uint32_t dead, uint32_t base);
bool if_input_has_pointer_capture(int pointer_id, int target_id);
int if_input_key_code_from_code(const char *code);
const char *if_input_key_from_code(const char *code, bool shift);
int if_input_location_from_code(const char *code);
int if_input_modifier_name(int modifiers, IllcaBuf *out);
int if_input_pointer_capture_target(int pointer_id);
int if_input_release_pointer_capture(int pointer_id);
int if_input_set_pointer_capture(int pointer_id, int target_id);

/* js.zig */
size_t if_js_gc_collect(IllcaJsRuntime *rt_opaque);
int if_js_gc_stats(IllcaJsRuntime *rt_opaque, IllcaJsGcStats *out);

/* main.zig */
void if_host_clear_cache(void);
bool if_host_link_at(float page_x, float page_y, uint8_t *buf, size_t cap);
int if_host_link_count(void);
int if_host_render(const char *url_in, int device_width, int device_height, float dpr, int mobile_mode, float scroll_y, int run_scripts, int flags, uint8_t *out_rgba, size_t out_cap, int *out_width, int *out_height, float *out_content_height, float *out_scale, uint8_t *title_buf, size_t title_cap, uint8_t *final_url_buf, size_t final_url_cap, uint8_t *err_buf, size_t err_cap);
int if_host_stats(size_t *out_engine_used, size_t *out_engine_peak, size_t *out_rss_bytes, float *out_cpu_percent);


/* mobile.zig */
void if_mobile_apply_meta(const IllcaViewportMeta *meta);
int if_mobile_compute_viewport(const IllcaViewportMeta *meta, int mode, float device_width, float device_height, float device_pixel_ratio, IllcaLayoutViewport *out);
int if_mobile_get_mode(void);
size_t if_mobile_js_prelude(uint8_t *buf, size_t cap);
int if_mobile_layout(IllcaLayoutViewport *out);
int if_mobile_meta(IllcaViewportMeta *out);
int if_mobile_orientation(void);
int if_mobile_output_size(int *out_width, int *out_height, float *out_effective_ratio);
void if_mobile_page_to_screen(float page_x, float page_y, float *out_x, float *out_y);
float if_mobile_parse_text_size_adjust(const uint8_t *css, size_t len);
int if_mobile_parse_viewport(const char *content, IllcaViewportMeta *out);
int if_mobile_resample(const uint32_t *src, int src_width, int src_height, uint32_t *dst, int dst_width, int dst_height);
bool if_mobile_rotate(void);
bool if_mobile_scan_document(IllcaNode *root);
void if_mobile_screen_to_page(float screen_x, float screen_y, float *out_x, float *out_y);
float if_mobile_scroll_x(void);
float if_mobile_scroll_y(void);
void if_mobile_set_content_size(float width, float height);
void if_mobile_set_device(float width, float height, float device_pixel_ratio);
void if_mobile_set_mode(int mode);
float if_mobile_set_scale(float scale);
void if_mobile_set_scroll(float x, float y);
int if_mobile_set_user_agent(const char *ua);
const char *if_mobile_text_size_adjust_css(void);
bool if_mobile_touch_feed(int action, int pointer_id, float x, float y, int64_t timestamp_ms, IllcaTouchEvent *out);
bool if_mobile_touch_poll(int64_t now_ms, IllcaTouchEvent *out);
const char *if_mobile_user_agent(void);
void if_mobile_visible_size(float *out_width, float *out_height);

/* net.zig */
void if_http_cache_clear(void);
size_t if_http_cache_count(void);
void if_http_cache_set_max_bytes(size_t max_bytes);
void if_http_clear_cookies(void);
size_t if_http_cookie_count(void);
int if_http_request(const char *url, const char *method, const char *headers_text, const uint8_t *body, size_t body_len, int max_redirects_in, IllcaHttpResponse *out, uint8_t *err, size_t errcap);
int if_http_range_header(uint64_t start, int64_t end_exclusive, uint8_t *out, size_t out_cap, size_t *out_len);
int if_http_parse_content_range(const char *value, uint64_t *start_out, uint64_t *end_exclusive_out, int64_t *total_out);
int if_http_get_range(const char *url, uint64_t start, int64_t end_exclusive, int max_redirects, IllcaHttpResponse *out, int64_t *total_out, uint8_t *err, size_t errcap);
typedef struct IllcaHttpStreamParser IllcaHttpStreamParser;
typedef struct { size_t max_header_bytes; uint64_t max_body_bytes; size_t max_chunk_bytes; size_t recv_bytes; size_t max_buffered_bytes; uint32_t flags; uint32_t reserved; } IllcaHttpStreamConfig;
typedef int (*IllcaHttpStreamHeadersFn)(void *ctx, int status, const char *headers_text, size_t headers_len);
typedef int (*IllcaHttpStreamDataFn)(void *ctx, const uint8_t *data, size_t len);
#define IF_HTTP_STREAM_DECODE_CONTENT 1u
#define IF_HTTP_STREAM_NO_BODY 2u
#define IF_HTTP_STREAM_ALLOW_BUFFERED_ENCODING 4u
IllcaHttpStreamParser *if_http_stream_parser_create(const IllcaHttpStreamConfig *config, IllcaHttpStreamHeadersFn on_headers, IllcaHttpStreamDataFn on_data, void *ctx);
void if_http_stream_parser_destroy(IllcaHttpStreamParser *parser);
int if_http_stream_parser_feed(IllcaHttpStreamParser *parser, const uint8_t *data, size_t len, size_t *consumed);
int if_http_stream_parser_finish(IllcaHttpStreamParser *parser);
int if_http_stream_parser_state(const IllcaHttpStreamParser *parser, int *status_out, uint64_t *raw_body_out, uint64_t *decoded_out);
int if_http_stream_request(const char *url, const char *method, const char *headers_text, const uint8_t *body, size_t body_len, int max_redirects, const IllcaHttpStreamConfig *config, IllcaHttpStreamHeadersFn on_headers, IllcaHttpStreamDataFn on_data, void *ctx, int *status_out, uint8_t *err, size_t errcap);
int if_http_stream_get_range(const char *url, uint64_t start, int64_t end_exclusive, int max_redirects, const IllcaHttpStreamConfig *config, IllcaHttpStreamHeadersFn on_headers, IllcaHttpStreamDataFn on_data, void *ctx, int64_t *total_out, uint8_t *err, size_t errcap);
int if_media_seek_position(const uint8_t *data, size_t len, double time_s, uint64_t track, uint64_t *offset_out, int64_t *block_offset_out, double *time_out, uint64_t *init_end_out);
int if_ogg_seek_position(const uint8_t *data, size_t len, double time_s, uint64_t *offset_out, double *time_out, uint64_t *init_end_out);
int if_webm_audio_decode_slice_at(const uint8_t *data, size_t len, double base_time_s, double start_s, double duration_s, IllcaPcm *out, uint8_t *err, size_t errcap);
int if_ogg_audio_decode_slice_at(const uint8_t *data, size_t len, double base_time_s, double start_s, double duration_s, IllcaPcm *out, uint8_t *err, size_t errcap);
bool if_proxy_no_proxy_match(const char *host, int port);
int if_proxy_resolve(const char *url, uint8_t *host_out, size_t host_cap, int *port_out, bool *has_auth_out);

/* psl.zig */
bool if_is_public_suffix(const char *host_in, bool include_private);
size_t if_psl_rule_count(bool include_private);
int if_public_suffix(const char *host_in, bool include_private, IllcaBuf *out);
int if_registrable_domain_ex(const char *host_in, bool include_private, IllcaBuf *out);

/* quic.zig */
int if_h3_cancel_push(IllcaH3Session *session_in, uint64_t push_id);
int if_h3_client_request(IllcaH3Session *session_in, const IllcaNet2Header *headers, size_t count, const uint8_t *body, size_t body_len, uint64_t *out_stream_id);
int if_h3_get_udp(const char *hostname, uint16_t port, const char *path, const IllcaTlsOptions *opts, int timeout_ms, int *out_status, uint8_t **out_body, size_t *out_body_len, IllcaNet2OwnedHeader **out_headers, size_t *out_header_count);
int if_h3_goaway(IllcaH3Session *session_in, uint64_t id);
bool if_h3_peer_settings_received(const IllcaH3Session *session);
int if_h3_server_next_request(IllcaH3Session *session_in, uint64_t *out_stream_id, IllcaNet2OwnedHeader **out_headers, size_t *out_count, uint8_t **out_body, size_t *out_body_len);
int if_h3_server_push(IllcaH3Session *session_in, uint64_t request_stream_id, const IllcaNet2Header *headers, size_t count, const uint8_t *body, size_t body_len, uint64_t *out_push_id);
int if_h3_server_respond(IllcaH3Session *session_in, uint64_t stream_id, const IllcaNet2Header *headers, size_t count, const uint8_t *body, size_t body_len);
void if_h3_session_destroy(IllcaH3Session *session_in);
IllcaH3Session * if_h3_session_new(IllcaQuicConn *conn_in);
int if_h3_session_process(IllcaH3Session *session_in);
int if_h3_session_set_callbacks(IllcaH3Session *session_in, IllcaH3HeadersFn on_headers, IllcaH3DataFn on_data, void *ctx, bool discard_body);
int if_h3_stream_result(IllcaH3Session *session_in, uint64_t stream_id, IllcaNet2OwnedHeader **out_headers, size_t *out_count, uint8_t **out_body, size_t *out_body_len);
int if_qpack_decode_state(IllcaQpackDecoder *dec, const uint8_t *data, size_t len, uint64_t stream_id, IllcaNet2OwnedHeader **out_headers, size_t *out_count, uint8_t *ack_out, size_t ack_cap, size_t *ack_len);
void if_qpack_decoder_destroy(IllcaQpackDecoder *dec);
uint64_t if_qpack_decoder_insert_count(const IllcaQpackDecoder *dec);
IllcaQpackDecoder * if_qpack_decoder_new(size_t capacity);
int if_qpack_decoder_on_encoder_data(IllcaQpackDecoder *dec, const uint8_t *data, size_t len);
int if_qpack_encode_state(IllcaQpackEncoder *enc, const IllcaNet2Header *headers, size_t count, bool use_huffman, uint8_t *out, size_t cap, size_t *out_len, uint8_t *stream_out, size_t stream_cap, size_t *stream_len);
void if_qpack_encoder_destroy(IllcaQpackEncoder *enc);
IllcaQpackEncoder * if_qpack_encoder_new(size_t capacity);
int if_qpack_encoder_on_decoder_data(IllcaQpackEncoder *enc, const uint8_t *data, size_t len);
void if_quic_ack_tracker_destroy(IllcaQuicAckTracker *tracker);
int if_quic_ack_tracker_encode(IllcaQuicAckTracker *tracker, uint64_t now_us, uint64_t ack_delay_exponent, uint8_t *out, size_t cap, size_t *out_len);
IllcaQuicAckTracker * if_quic_ack_tracker_new();
bool if_quic_ack_tracker_on_packet(IllcaQuicAckTracker *tracker, uint64_t pn, bool ack_eliciting, uint64_t now_us);
bool if_quic_ack_tracker_should_ack(const IllcaQuicAckTracker *tracker, uint64_t now_us, uint64_t max_ack_delay_us);
IllcaQuicConn * if_quic_conn_client_new(const char *hostname, const char *alpn, const IllcaTlsOptions *opts);
void if_quic_conn_close(IllcaQuicConn *conn_in, uint64_t error_code, const char *reason);
bool if_quic_conn_closed(const IllcaQuicConn *conn);
void if_quic_conn_destroy(IllcaQuicConn *conn_in);
int if_quic_conn_feed(IllcaQuicConn *conn_in, const uint8_t *data, size_t len, uint64_t now_us_in);
bool if_quic_conn_handshake_done(const IllcaQuicConn *conn);
int if_quic_conn_key_update(IllcaQuicConn *conn_in);
int if_quic_conn_on_timeout(IllcaQuicConn *conn_in, uint64_t now_us_in);
int if_quic_conn_open_stream(IllcaQuicConn *conn_in, bool bidi, uint64_t *out_id);
void if_quic_conn_path_challenge(IllcaQuicConn *conn_in);
void if_quic_conn_ping(IllcaQuicConn *conn_in);
int if_quic_conn_poll(IllcaQuicConn *conn_in, uint8_t *out, size_t cap, size_t *out_len, uint64_t now_us_in);
int if_quic_conn_recv_datagram(IllcaQuicConn *conn_in, uint8_t *out, size_t cap, size_t *out_len);
int if_quic_conn_send_datagram(IllcaQuicConn *conn_in, const uint8_t *data, size_t len);
IllcaQuicConn * if_quic_conn_server_new(const uint8_t *cert_der, size_t cert_len, const uint8_t *priv, const char *alpn, uint32_t flags);
int if_quic_conn_stats(const IllcaQuicConn *conn_in, uint64_t *out, size_t cap);
int if_quic_conn_stop_sending(IllcaQuicConn *conn_in, uint64_t stream_id, uint64_t error_code);
int if_quic_conn_stream_recv(IllcaQuicConn *conn_in, uint64_t stream_id, uint8_t *out, size_t cap, size_t *out_len, bool *out_fin);
int if_quic_conn_stream_reset(IllcaQuicConn *conn_in, uint64_t stream_id, uint64_t error_code);
int if_quic_conn_stream_send(IllcaQuicConn *conn_in, uint64_t stream_id, const uint8_t *data, size_t len, bool fin);
int if_quic_initial_keys(const uint8_t *dcid, size_t dcid_len, IllcaQuicKeys *client_keys, IllcaQuicKeys *server_keys);
int if_quic_keys_from_secret(const uint8_t *secret, size_t secret_len, int kind, IllcaQuicKeys *out);
int if_quic_packet_protect(const IllcaQuicKeys *keys_in, const uint8_t *header, size_t header_len, size_t pn_offset, uint64_t packet_number, const uint8_t *payload, size_t payload_len, uint8_t *out, size_t cap, size_t *out_len);
int if_quic_packet_unprotect(const IllcaQuicKeys *keys_in, const uint8_t *packet, size_t packet_len, size_t pn_offset, uint64_t largest_received, bool have_largest, uint8_t *out_payload, size_t cap, size_t *out_len, uint64_t *out_packet_number, size_t *out_header_len);
size_t if_quic_recv_stream_contiguous(const IllcaQuicRecvStream *stream);
void if_quic_recv_stream_destroy(IllcaQuicRecvStream *stream);
int if_quic_recv_stream_insert(IllcaQuicRecvStream *stream, uint64_t offset, const uint8_t *data, size_t len, bool fin);
IllcaQuicRecvStream * if_quic_recv_stream_new(size_t max_data);
int if_quic_recv_stream_read(IllcaQuicRecvStream *stream, uint8_t *out, size_t cap, size_t *out_len, bool *out_fin);
bool if_quic_sender_can_send(const IllcaQuicSender *sender, size_t bytes);
void if_quic_sender_destroy(IllcaQuicSender *sender);
uint64_t if_quic_sender_loss_time(const IllcaQuicSender *sender);
IllcaQuicSender * if_quic_sender_new(uint64_t max_datagram);
int if_quic_sender_on_ack(IllcaQuicSender *sender, uint64_t largest_ack, uint64_t ack_delay_us, const uint64_t *ranges, size_t range_count, uint64_t now_us, uint64_t *out_acked, uint64_t *out_lost);
void if_quic_sender_on_ecn_ce(IllcaQuicSender *sender, uint64_t now_us);
int if_quic_sender_on_loss_timeout(IllcaQuicSender *sender, uint64_t now_us, uint64_t *out_lost);
void if_quic_sender_on_pto(IllcaQuicSender *sender);
int if_quic_sender_on_sent(IllcaQuicSender *sender, uint64_t pn, size_t bytes, bool ack_eliciting, bool in_flight, uint64_t now_us);
int if_quic_sender_stats(const IllcaQuicSender *sender, IllcaQuicSenderStats *out);
int if_quic_udp_server_once(uint16_t port, const uint8_t *cert_der, size_t cert_len, const uint8_t *priv, const char *alpn, uint32_t flags, int timeout_ms, IllcaQuicUdpHandlerFn handler, void *handler_ctx);

/* render.zig */
bool if_image_natural_size(const char *url, int *out_w, int *out_h);
int if_image_register(const char *url, const uint8_t *rgba, int width, int height);
void if_image_registry_clear(void);
float if_text_width_weight(const char *text, float font_size, int weight);

/* security.zig */
bool if_corp_allows(const char *corp, const char *resource_url, const char *page_url);
bool if_cross_origin_isolated(const char *coop, const char *coep);
bool if_csp_allows_eval(const IllcaCsp *csp_in);
bool if_csp_allows_inline(const IllcaCsp *csp_in, const char *directive, const char *nonce, const char *hash_alg, const char *hash_b64);
bool if_csp_allows_url_ex(const IllcaCsp *csp_in, const char *directive, const char *url, const char *page_url, const char *nonce, const char *hash_alg, const char *hash_b64, bool parser_inserted);
bool if_csp_allows_wasm_eval(const IllcaCsp *csp_in);
bool if_csp_block_mixed_content(const IllcaCsp *csp_in);
bool if_csp_frame_ancestors_allows(const IllcaCsp *csp_in, const char *ancestor_url, const char *page_url);
bool if_csp_has_directive(const IllcaCsp *csp_in, const char *directive);
int if_csp_hash_source(const char *alg, const uint8_t *data, size_t len, IllcaBuf *out);
int if_csp_report_endpoints(const IllcaCsp *csp_in, IllcaBuf *out);
int if_csp_sandbox_flags(const IllcaCsp *csp_in);
bool if_csp_trusted_type_policy_allowed(const IllcaCsp *csp_in, const char *policy_name);
bool if_csp_trusted_types_required(const IllcaCsp *csp_in);
bool if_csp_upgrade_insecure(const IllcaCsp *csp_in);
int if_csp_violation_json(const char *directive, const char *blocked_url, const char *page_url, const char *disposition, IllcaBuf *out);
int if_devtools_console(void *dt_in, const char *level, const char *text);
void if_devtools_destroy(void *dt_in);
int if_devtools_dispatch(void *dt_in, const char *message_json, IllcaBuf *out);
int if_devtools_drain_events(void *dt_in, IllcaBuf *out);
int if_devtools_network(void *dt_in, const char *request_id, const char *url, const char *method, int status);
void * if_devtools_new(const IllcaDevToolsHost *host);
bool if_is_potentially_trustworthy(const char *url);
int if_mixed_content_block(const char *page_url, const char *resource_url, bool upgrade, IllcaBuf *out_url);
int if_password_generate(size_t length, bool include_symbols, IllcaBuf *out);
int if_password_strength(const char *password);
bool if_permissions_policy_allows(const char *header, const char *feature, const char *origin, const char *self_origin);
int if_referrer_policy_apply(const char *policy, const char *page_url, const char *target_url, IllcaBuf *out);
int if_registrable_domain(const char *host_in, IllcaBuf *out);
bool if_same_site(const char *a, const char *b);
int if_sandbox_apply_linux(int kind);
int if_sandbox_plan(const char *platform, int kind, IllcaBuf *out);
int if_site_isolation_assign(void *iso_in, const char *url);
size_t if_site_isolation_count(const void *iso_in);
void if_site_isolation_destroy(void *iso_in);
void *if_site_isolation_new(size_t max_processes);
void if_site_isolation_release(void *iso_in, const char *url);
int if_site_key(const char *url, IllcaBuf *out);
size_t if_sync_count(const void *store_in);
void if_sync_destroy(void *store_in);
int if_sync_export_since(void *store_in, int64_t since_ms, IllcaBuf *out);
int if_sync_get(void *store_in, const char *collection, const char *id, IllcaBuf *out);
int if_sync_load(void *store_in, const char *path);
int if_sync_merge(void *store_in, const char *ndjson, int *out_applied);
void *if_sync_new(const char *device_id);
int if_sync_put(void *store_in, const char *collection, const char *id, const char *payload_json, int64_t updated_ms, bool deleted);
int if_sync_save(void *store_in, const char *path);
int if_totp_code(const char *secret_base32, int64_t unix_seconds, uint32_t period, uint32_t digits, uint8_t *out, size_t out_cap);
int if_vault_add(void *v_in, const char *origin, const char *username, const char *password, const char *notes, const char *totp_secret, int64_t updated_ms);
size_t if_vault_count(const void *v_in);
void if_vault_destroy(void *v_in);
int if_vault_get(void *v_in, const char *origin, const char *username, IllcaBuf *out_password);
bool if_vault_is_unlocked(const void *v_in);
int if_vault_list(void *v_in, const char *origin_filter, IllcaBuf *out);
int if_vault_load(void *v_in, const char *path, const char *master_password);
void if_vault_lock(void *v_in);
void *if_vault_new(void);
int if_vault_remove(void *v_in, const char *origin, const char *username);
int if_vault_save(void *v_in, const char *path, const char *master_password);
int if_vault_unlock_new(void *v_in, const char *master_password, uint32_t iterations);

/* tls.zig */
int if_ech_config_info(const uint8_t *config_list, size_t config_list_len, uint8_t *out_public_name, size_t cap, uint8_t *out_config_id, uint16_t *out_aead_id);
int if_ech_open_payload(const uint8_t *config_list, size_t config_list_len, const uint8_t *private_key, const uint8_t *enc, const uint8_t *payload, size_t payload_len, const uint8_t *aad, size_t aad_len, uint8_t *out, size_t out_cap, size_t *out_len);
int if_ech_seal_payload(const uint8_t *config_list, size_t config_list_len, const uint8_t *inner, size_t inner_len, const uint8_t *aad, size_t aad_len, uint8_t *out_enc, uint8_t *out_payload, size_t out_payload_cap, size_t *out_payload_len);
int if_ocsp_verify(const uint8_t *ocsp, size_t ocsp_len, const uint8_t *leaf_der, size_t leaf_len, const uint8_t *issuer_der, size_t issuer_len, int64_t now_unix, int *out_status);
void if_tls_clear_ech_configs(void);
void if_tls_clear_session_cache(void);
int if_tls_ech_accepted(const IllcaTlsConn *conn_in);
int if_tls_ocsp_status(const IllcaTlsConn *conn_in);
int if_tls_server_accept_fd(int fd, const uint8_t *cert_der, size_t cert_len, const uint8_t *priv, const char *alpn, const uint8_t *ech_config_list, size_t ech_config_list_len, const uint8_t *ech_priv, const uint8_t *retry_configs, size_t retry_configs_len, uint32_t flags, IllcaTlsConn **out, uint8_t *err, size_t errcap);
size_t if_tls_session_cache_count(void);
bool if_tls_session_resumed(const IllcaTlsConn *conn_in);
int if_tls_set_ech_config(const char *hostname, const uint8_t *config_list, size_t config_list_len);

/* video.zig */
int if_aes128_cbc_decrypt(const uint8_t *key, const uint8_t *iv, size_t iv_len, uint8_t *data, size_t len);
int if_aes128_cbc_encrypt(const uint8_t *key, const uint8_t *iv, size_t iv_len, uint8_t *data, size_t len);
int if_aes128_ctr_crypt(const uint8_t *key, const uint8_t *iv, size_t iv_len, uint8_t *data, size_t len);
int if_aes128_decrypt_block(const uint8_t *key, const uint8_t *input, uint8_t *output);
int if_aes128_encrypt_block(const uint8_t *key, const uint8_t *input, uint8_t *output);
int if_eme_add_key(AmMediaKeys *keys, const uint8_t *kid, const uint8_t *key);
bool if_eme_cdm_available(const uint8_t *name, size_t len);
int if_eme_close(AmMediaKeySession *session);
AmMediaKeys * if_eme_create_media_keys(const uint8_t *name, size_t len);
AmMediaKeySession * if_eme_create_session(AmMediaKeys *keys);
int if_eme_decrypt(AmMediaKeys *keys, const uint8_t *kid, const uint8_t *iv, size_t iv_len, uint8_t *data, size_t len, int mode, const uint32_t *subsamples, size_t subsample_count);
void if_eme_destroy_media_keys(AmMediaKeys *keys);
void if_eme_destroy_session(AmMediaKeySession *session);
int if_eme_generate_request(AmMediaKeySession *session, const uint8_t *init_data_type, size_t init_data_type_len, const uint8_t *init_data, size_t init_data_len, uint8_t *err, size_t errcap);
size_t if_eme_key_statuses(const AmMediaKeySession *session, uint8_t (*kids_out)[16], int *statuses_out, size_t cap);
bool if_eme_key_system_supported(const uint8_t *name, size_t len);
bool if_eme_poll_event(AmMediaKeySession *session, int *event_type, uint8_t *out, size_t cap, size_t *out_len);
int if_eme_register_cdm_plugin(AmMediaKeys *keys, int (*callback)(void *user, int key_system, const uint8_t *response, size_t response_len, AmMediaKeys *media_keys), void *user);
int if_eme_remove(AmMediaKeySession *session);
size_t if_eme_session_id(const AmMediaKeySession *session, uint8_t *out, size_t cap);
int if_eme_session_state(const AmMediaKeySession *session);
int if_eme_update(AmMediaKeySession *session, const uint8_t *response, size_t response_len, uint8_t *err, size_t errcap);
double if_eme_session_expiration(const AmMediaKeySession *session);
int if_eme_set_expiration(AmMediaKeySession *session, double expiration);
int if_eme_set_key_status(AmMediaKeySession *session, const uint8_t *kid, int status);
int if_eme_expire_keys(AmMediaKeySession *session, double now);
AmMediaKeySession * if_eme_create_session_type(AmMediaKeys *keys, int session_type);
int if_eme_session_type(const AmMediaKeySession *session);
int if_eme_message_type(const AmMediaKeySession *session);
int if_eme_load(AmMediaKeySession *session, const uint8_t *session_id, size_t session_id_len);
int if_eme_serialize_session(const AmMediaKeySession *session, uint8_t *out, size_t cap, size_t *out_len);
int if_eme_restore_session(AmMediaKeySession *session, const uint8_t *data, size_t len);
void if_mse_abort(AmSourceBuffer *sb);
AmSourceBuffer * if_mse_add_source_buffer(AmMediaSource *ms, const uint8_t *mime, size_t mime_len);
int if_mse_append_buffer(AmSourceBuffer *sb, const uint8_t *data, size_t len, double timestamp, double duration);
int if_mse_append_buffer_auto(AmSourceBuffer *sb, const uint8_t *data, size_t len);
int if_mse_seek(AmSourceBuffer *sb, double time_s, double *out_keyframe_time);
AmMseStreamFeeder *if_mse_stream_create(AmSourceBuffer *sb);
void if_mse_stream_destroy(AmMseStreamFeeder *feeder);
int if_mse_stream_feed(AmMseStreamFeeder *feeder, const uint8_t *data, size_t len, bool final);
size_t if_mse_stream_pending(const AmMseStreamFeeder *feeder);
int if_mse_stream_appended(const AmMseStreamFeeder *feeder, size_t *segments, uint64_t *bytes);
int if_mse_append_encrypted(AmSourceBuffer *sb, AmMediaKeys *keys, const uint8_t *kid, const uint8_t *iv, size_t iv_len, int mode, const uint8_t *data, size_t len, double timestamp, double duration, const uint32_t *subsamples, size_t subsample_count);
size_t if_mse_buffered(const AmSourceBuffer *sb, double *starts, double *ends, size_t cap);
AmMediaSource * if_mse_create();
int if_mse_decode_next_h264(AmSourceBuffer *sb, IllcaH264Frame *out, double *timestamp, double *duration, uint8_t *err, size_t errcap);
void if_mse_destroy(AmMediaSource *ms);
void if_mse_end_of_stream(AmMediaSource *ms);
int if_mse_parse_timing(const uint8_t *data, size_t len, double *timestamp, double *duration);
int if_mse_read_at(const AmSourceBuffer *sb, double time, const uint8_t **out, size_t *out_len, double *timestamp, double *duration);
int if_mse_remove_range(AmSourceBuffer *sb, double start, double end);
int if_mse_remove_source_buffer(AmMediaSource *ms, AmSourceBuffer *sb);
size_t if_mse_segment_count(const AmSourceBuffer *sb);
int if_mse_segment_data(const AmSourceBuffer *sb, size_t index, const uint8_t **out, size_t *out_len, double *timestamp, double *duration);
void if_mse_set_append_window(AmSourceBuffer *sb, double start, double end);
void if_mse_set_current_time(AmMediaSource *ms, double time);
void if_mse_set_duration(AmMediaSource *ms, double duration);
void if_mse_set_playback_rate(AmMediaSource *ms, double rate);
void if_mse_set_timestamp_offset(AmSourceBuffer *sb, double offset);
int if_mse_state(const AmMediaSource *ms, int *ready_state, double *duration, double *current_time, double *playback_rate, size_t *buffer_count);
int if_pssh_parse(const uint8_t *data, size_t len, IllcaPsshInfo *info, uint8_t (*kids)[16], size_t kid_cap);
int if_av1_next_obu(const uint8_t *data, size_t len, size_t offset, size_t *next_offset, IllcaAv1Info *info);
int if_av1_parse_obu(const uint8_t *data, size_t len, IllcaAv1Info *info);
int if_h264_decode_slice(const uint8_t *nal, size_t len, const IllcaH264Sps *sps, const IllcaH264Pps *pps, const IllcaH264Frame *ref0, const IllcaH264Frame *ref1, IllcaH264Frame *out, uint8_t *err, size_t errcap);
int if_mp4_decode_h264_sample(const uint8_t *data, size_t len, size_t track_index, size_t sample_index, const IllcaH264Frame *ref0, IllcaH264Frame *out, uint8_t *err, size_t errcap);
int if_mp4_h264_config(const uint8_t *data, size_t len, IllcaH264Sps *sps, IllcaH264Pps *pps, size_t *length_size);
int if_vp9_parse_frame(const uint8_t *data, size_t len, IllcaVp9Info *info);

/* wasm.zig */
int64_t if_wasm_instance_memory_grow(AmWasmInstance *inst, uint32_t mem_index, uint64_t delta);
int if_wasm_instance_table_get(const AmWasmInstance *inst, uint32_t table_index, uint64_t index, uint64_t *out);
int64_t if_wasm_instance_table_grow(AmWasmInstance *inst, uint32_t table_index, uint64_t delta);
int64_t if_wasm_instance_table_length(const AmWasmInstance *inst, uint32_t table_index);
int if_wasm_instance_table_set(AmWasmInstance *inst, uint32_t table_index, uint64_t index, uint64_t value);
int if_wasm_module_func_param_count(const AmWasmModule *m, uint32_t func_index);
int if_wasm_module_func_param_type(const AmWasmModule *m, uint32_t func_index, uint32_t i);
int if_wasm_module_func_result_count(const AmWasmModule *m, uint32_t func_index);
int if_wasm_module_func_result_type(const AmWasmModule *m, uint32_t func_index, uint32_t i);
size_t if_wasm_module_import_count(const AmWasmModule *m);
int if_wasm_module_import_kind(const AmWasmModule *m, size_t i);
const char * if_wasm_module_import_module(const AmWasmModule *m, size_t i);
const char * if_wasm_module_import_name(const AmWasmModule *m, size_t i);

/* webapi.zig */
int if_wa_idb_cursor_advance(IllcaWaIdbCursor *cursor, size_t count);
int if_wa_idb_cursor_continue(IllcaWaIdbCursor *cursor, const char *seek_key);
int if_wa_idb_cursor_delete(IllcaWaIdbManager *mgr, IllcaWaIdbCursor *cursor);
void if_wa_idb_cursor_destroy(IllcaWaIdbCursor *cursor);
int if_wa_idb_cursor_key(const IllcaWaIdbCursor *cursor, char **out);
int if_wa_idb_cursor_primary_key(const IllcaWaIdbCursor *cursor, char **out);
int if_wa_idb_cursor_update(IllcaWaIdbManager *mgr, IllcaWaIdbCursor *cursor, const char *value_json, char **out_key);
bool if_wa_idb_cursor_valid(const IllcaWaIdbCursor *cursor);
int if_wa_idb_cursor_value(const IllcaWaIdbCursor *cursor, char **out);
int if_wa_idb_databases(IllcaWaIdbManager *mgr, char **out);
int if_wa_idb_key_compare(const char *a, const char *b);
IllcaWaIdbCursor * if_wa_idb_open_cursor(IllcaWaIdbDatabase *db, const char *store_name, const char *index_name, const char *lower, bool lower_open, const char *upper, bool upper_open, int direction);
const char *if_wa_js_prelude(void);
size_t if_wa_js_prelude_len(void);
int if_wa_mse_abort(IllcaWaMseSourceBuffer *buffer_in);
IllcaWaMseSourceBuffer * if_wa_mse_add_source_buffer(IllcaWaMseMediaSource *source, const char *mime_type);
int if_wa_mse_append_buffer(IllcaWaMseSourceBuffer *buffer_in, const uint8_t *data, size_t len, double segment_start, double segment_end);
int if_wa_mse_append_stream(IllcaWaMseSourceBuffer *buffer_in, const uint8_t *data, size_t len);
size_t if_wa_mse_buffer_bytes(const IllcaWaMseSourceBuffer *buffer_in);
bool if_wa_mse_buffer_updating(const IllcaWaMseSourceBuffer *buffer_in);
int if_wa_mse_buffered(const IllcaWaMseSourceBuffer *buffer_in, char **out);
void if_wa_mse_destroy(IllcaWaMseMediaSource *source);
int if_wa_mse_drain_events(IllcaWaMseMediaSource *source, IllcaWaMseSourceBuffer *buffer_in, char **out);
double if_wa_mse_duration(const IllcaWaMseMediaSource *source);
int if_wa_mse_end_of_stream(IllcaWaMseMediaSource *source, const char *error_name);
bool if_wa_mse_is_type_supported(const char *mime_type);
IllcaWaMseMediaSource * if_wa_mse_new();
int if_wa_mse_open(IllcaWaMseMediaSource *source);
int if_wa_mse_ready_state(const IllcaWaMseMediaSource *source);
int if_wa_mse_remove_range(IllcaWaMseSourceBuffer *buffer_in, double start, double end);
int if_wa_mse_remove_source_buffer(IllcaWaMseMediaSource *source, IllcaWaMseSourceBuffer *buffer_in);
int if_wa_mse_set_append_window(IllcaWaMseSourceBuffer *buffer_in, double start, double end);
int if_wa_mse_set_duration(IllcaWaMseMediaSource *source, double duration);
int if_wa_mse_set_mode(IllcaWaMseSourceBuffer *buffer_in, int mode);
int if_wa_mse_set_timestamp_offset(IllcaWaMseSourceBuffer *buffer_in, double offset);
size_t if_wa_mse_source_buffer_count(const IllcaWaMseMediaSource *source);

/* webgl.zig */
int if_gl_bind_attrib_location(AmGl *gl, unsigned int program, unsigned int index, const char *name);
void if_gl_bind_renderbuffer(AmGl *gl, unsigned int rb);
void if_gl_blend_equation(AmGl *gl, int mode);
void if_gl_blend_equation_separate(AmGl *gl, int rgb, int a);
int if_gl_check_framebuffer_status(AmGl *gl);
void if_gl_clear_stencil(AmGl *gl, int s);
int if_gl_copy_tex_image_2d(AmGl *gl, int target, int level, int x, int y, int width, int height);
void if_gl_delete_renderbuffer(AmGl *gl, unsigned int rb_id);
void if_gl_depth_range(AmGl *gl, float near, float far);
int if_gl_framebuffer_renderbuffer(AmGl *gl, int attachment, unsigned int rb_id);
int if_gl_framebuffer_texture_cube(AmGl *gl, int face, unsigned int texture);
unsigned int if_gl_gen_renderbuffer(AmGl *gl);
int if_gl_get_active_attrib(const AmGl *gl, unsigned int program, unsigned int index, uint8_t *name_out, size_t cap, int *size_out, int *type_out);
int if_gl_get_active_uniform(const AmGl *gl, unsigned int program, unsigned int index, uint8_t *name_out, size_t cap, int *size_out, int *type_out);
int if_gl_get_parameter(AmGl *gl, int pname);
void if_gl_pixel_storei(AmGl *gl, int pname, int param);
void if_gl_polygon_offset(AmGl *gl, float factor, float units);
int if_gl_read_pixels(AmGl *gl, int x, int y, int w, int h, uint8_t *out);
int if_gl_read_stencil(AmGl *gl, int x, int y);
int if_gl_renderbuffer_storage(AmGl *gl, int format, int width, int height);
void if_gl_sample_coverage(AmGl *gl, float value, bool invert);
void if_gl_stencil_func(AmGl *gl, int func, int ref, unsigned int mask);
void if_gl_stencil_func_separate(AmGl *gl, int face, int func, int ref, unsigned int mask);
void if_gl_stencil_mask(AmGl *gl, unsigned int mask);
void if_gl_stencil_mask_separate(AmGl *gl, int face, unsigned int mask);
void if_gl_stencil_op(AmGl *gl, int sfail, int dpfail, int dppass);
void if_gl_stencil_op_separate(AmGl *gl, int face, int sfail, int dpfail, int dppass);
int if_gl_tex_sub_image_2d(AmGl *gl, int target, int level, int xoff, int yoff, int width, int height, int format, const uint8_t *data);
void if_gl_uniform_1iv(AmGl *gl, int location, const int *v, size_t count);
void if_gl_uniform_2fv(AmGl *gl, int location, const float *v, size_t count);
void if_gl_uniform_3fv(AmGl *gl, int location, const float *v, size_t count);
void if_gl_vertex_attrib_1f(AmGl *gl, unsigned int index, float x);
void if_gl_vertex_attrib_2f(AmGl *gl, unsigned int index, float x, float y);
void if_gl_vertex_attrib_3f(AmGl *gl, unsigned int index, float x, float y, float z);
int if_gpu_begin_render_pass(AmGpuDevice *dev, unsigned int texture, unsigned int depth_texture, float r, float g, float b, float a, float depth_clear, int stencil_clear, int load_op);
int if_gpu_bind_group_add_buffer(AmGpuDevice *dev, unsigned int group, int binding, unsigned int buffer, size_t offset, size_t size);
int if_gpu_bind_group_add_sampler(AmGpuDevice *dev, unsigned int group, int binding, unsigned int sampler);
int if_gpu_bind_group_add_texture(AmGpuDevice *dev, unsigned int group, int binding, unsigned int texture);
uint8_t * if_gpu_buffer_data(AmGpuDevice *dev, unsigned int buffer);
int if_gpu_copy_buffer_to_buffer(AmGpuDevice *dev, unsigned int src_id, size_t src_off, unsigned int dst_id, size_t dst_off, size_t size);
int if_gpu_copy_buffer_to_texture(AmGpuDevice *dev, unsigned int buffer, size_t offset, size_t bytes_per_row, unsigned int texture, int width, int height);
int if_gpu_copy_texture_to_buffer(AmGpuDevice *dev, unsigned int texture, unsigned int buffer, size_t offset, size_t bytes_per_row);
int if_gpu_copy_texture_to_texture(AmGpuDevice *dev, unsigned int src_id, unsigned int dst_id, int width, int height);
unsigned int if_gpu_create_bind_group(AmGpuDevice *dev);
unsigned int if_gpu_create_buffer(AmGpuDevice *dev, size_t size, int usage);
unsigned int if_gpu_create_pipeline(AmGpuDevice *dev, unsigned int shader, bool compute, size_t stride, int topology);
unsigned int if_gpu_create_sampler(AmGpuDevice *dev, int mag, int min, int wrap_u, int wrap_v);
unsigned int if_gpu_create_shader(AmGpuDevice *dev, const char *source);
unsigned int if_gpu_create_texture(AmGpuDevice *dev, int width, int height, int format, int usage);
void if_gpu_destroy(AmGpuDevice *dev_in);
void if_gpu_destroy_buffer(AmGpuDevice *dev, unsigned int buffer);
void if_gpu_destroy_texture(AmGpuDevice *dev, unsigned int texture);
int if_gpu_dispatch(AmGpuDevice *dev, int x, int y, int z);
int if_gpu_draw(AmGpuDevice *dev, int vertex_count, int first_vertex);
int if_gpu_draw_indexed(AmGpuDevice *dev, int index_count, int first_index, int base_vertex);
void if_gpu_end_pass(AmGpuDevice *dev);
int if_gpu_get_limits(const AmGpuDevice *dev, int *out, size_t cap);
AmGpuDevice * if_gpu_new(int width, int height);
int if_gpu_pipeline_add_attribute(AmGpuDevice *dev, unsigned int pipeline, int location, size_t offset, int format);
void if_gpu_pipeline_set_blend(AmGpuDevice *dev, unsigned int pipeline, bool enabled, int src, int dst);
void if_gpu_pipeline_set_cull(AmGpuDevice *dev, unsigned int pipeline, int cull, bool front_ccw);
void if_gpu_pipeline_set_depth(AmGpuDevice *dev, unsigned int pipeline, bool test_enabled, bool write, int func);
void if_gpu_pipeline_set_stencil(AmGpuDevice *dev, unsigned int pipeline, bool test_enabled, int func, int pass_op, int fail_op);
const uint32_t * if_gpu_pixels(const AmGpuDevice *dev);
int if_gpu_read_buffer(AmGpuDevice *dev, unsigned int buffer, size_t offset, void *out, size_t size);
uint32_t if_gpu_read_pixel(const AmGpuDevice *dev, int x, int y);
int if_gpu_read_texture(AmGpuDevice *dev, unsigned int texture, uint8_t *out, size_t bytes_per_row);
int if_gpu_resize(AmGpuDevice *dev, int width, int height);
void if_gpu_set_bind_group(AmGpuDevice *dev, unsigned int group);
void if_gpu_set_blend_constant(AmGpuDevice *dev, float r, float g, float b, float a);
void if_gpu_set_index_buffer(AmGpuDevice *dev, unsigned int buffer, size_t offset, int format);
void if_gpu_set_pipeline(AmGpuDevice *dev, unsigned int pipeline);
void if_gpu_set_scissor(AmGpuDevice *dev, int x, int y, int w, int h);
void if_gpu_set_stencil_reference(AmGpuDevice *dev, int ref);
void if_gpu_set_vertex_buffer(AmGpuDevice *dev, int slot, unsigned int buffer, size_t offset);
void if_gpu_set_viewport(AmGpuDevice *dev, float x, float y, float w, float h, float min_depth, float max_depth);
int if_gpu_submit(AmGpuDevice *dev);
uint32_t * if_gpu_texture_pixels(AmGpuDevice *dev, unsigned int texture);
int if_gpu_write_buffer(AmGpuDevice *dev, unsigned int buffer, size_t offset, const void *data, size_t size);
int if_gpu_write_texture(AmGpuDevice *dev, unsigned int texture, int x, int y, int width, int height, const uint8_t *data, size_t bytes_per_row);

/* websocket.zig */
int if_ws_assembler_set_pmd(IllcaWsAssembler *a, const IllcaWsPmdParams *params, bool is_client);
int if_ws_frame_encode_rsv(uint8_t opcode, bool fin, uint8_t rsv, const uint8_t *payload, size_t payload_len, const uint8_t *mask_key, uint8_t *out, size_t cap, size_t *out_len);
int if_ws_frame_parse_ex(const uint8_t *data, size_t len, IllcaWsFrame *out, bool allow_rsv1);
int if_ws_handshake_request_ex(const char *host, const char *path, const char *key, const char *subprotocol, const char *extensions, uint8_t *out, size_t cap, size_t *out_len);
int if_ws_handshake_response_ex(const char *key, const char *subprotocol, const char *extensions, uint8_t *out, size_t cap, size_t *out_len);
int if_ws_pmd_compress(IllcaWsPmdState *state, const uint8_t *data, size_t len, uint8_t **out_data, size_t *out_len);
int if_ws_pmd_decompress(IllcaWsPmdState *state, const uint8_t *data, size_t len, uint8_t **out_data, size_t *out_len);
void if_ws_pmd_destroy(IllcaWsPmdState *state);
IllcaWsPmdState * if_ws_pmd_new(const IllcaWsPmdParams *params, bool is_client, size_t max_message);
int if_ws_pmd_offer(uint8_t *out, size_t cap, size_t *out_len);
int if_ws_pmd_parse(const char *value, IllcaWsPmdParams *params);

/* integration declarations */
int if_aac_decode_adts(const uint8_t *data, size_t len, IllcaPcm *out, IllcaAacInfo *info, uint8_t *err, size_t errcap);
int if_aac_decode_mp4(const uint8_t *data, size_t len, IllcaPcm *out, IllcaAacInfo *info, uint8_t *err, size_t errcap);
int if_devtools_heap_object(void *dt, const char *name, uint64_t size, int64_t count_delta);
int if_devtools_profiler_sample(void *dt, int depth, const char *function_name, const char *url, int line, int column);
int if_devtools_set_cookies(void *dt, const char *cookies_json);
int if_devtools_set_dom_html(void *dt, const char *html, const char *page_url);
int if_devtools_set_tab_id(void *dt, int tab_id);
size_t if_ea_notifications_shown_count(const IllcaEaExtContext *ctx);
void if_ea_set_ui_host(IllcaEaExtContext *ctx, IllcaEaUiFn fn_ptr, void *ud);
bool if_ea_ui_host_registered(const IllcaEaExtContext *ctx);
int if_ext_capture_active_tab(void);
void if_ext_capture_set_active_tab(int tab_id);
void if_ext_capture_set_provider(IllcaCaptureProviderFn provider, void *ctx);
int if_ext_capture_visible_tab_options(int tab_id, const char *options_json, IllcaBuf *out_data_url);
int if_ext_set_locale_source(const char *ext_dir, const char *locale);
int if_ftp_active_mode(void);
void if_ftp_set_active_mode(int mode);
int if_tor_ntor_derive(const uint8_t *identity, const uint8_t *ntor_key, const uint8_t *x_priv, const uint8_t *y_pub, const uint8_t *auth, uint8_t *out_keys, bool *out_auth_ok);
int if_tor_ntor_selftest(IllcaBuf *out_json);
int if_trust_anchors_system(IllcaBuf *out_pem, size_t *out_count, IllcaBuf *out_source);
int if_trust_verify_system(const uint8_t *chain_pem, size_t chain_len, const char *hostname, int64_t now_unix, uint8_t *err, size_t errcap);
int if_vp8_decode_frame(IllcaVp8Decoder *decoder, const uint8_t *data, size_t len, uint8_t *y, uint8_t *u, uint8_t *v, size_t y_stride, size_t uv_stride, IllcaVp8DecodeInfo *info);
IllcaVp8Decoder * if_vp8_decoder_create();
void if_vp8_decoder_destroy(IllcaVp8Decoder *decoder);

/* audio.zig */
int if_opus_decode_ogg(const uint8_t *data, size_t len, IllcaPcm *out, IllcaOpusInfo *info, uint8_t *err, size_t errcap);

/* base.zig */

/* canvas.zig */
size_t if_canvas_shape_text(const AmCanvas *cv, const char *text, float *advances, uint8_t *forms, size_t cap);
int if_path2d_add_svg(AmPath2D *p, const char *svg);
AmPath2D * if_path2d_new_svg(const char *svg);

/* compositor.zig */
void if_layer_animate_cubic_bezier(AmLayer *layer, float duration, float x1, float y1, float x2, float y2, float to_opacity, float to_x, float to_y);
void if_layer_animate_transform(AmLayer *layer, float duration, int easing, float to_opacity, float to_x, float to_y, float to_scale, float to_rotation);
void if_layer_clear_transform_3d(AmLayer *layer);
float if_layer_depth(AmLayer *layer);
float if_layer_perspective(const AmLayer *layer);
bool if_layer_preserve_3d(const AmLayer *layer);
void if_layer_set_backdrop_filter(AmLayer *layer, float blur, float brightness, float contrast, float grayscale, float sepia, float invert_amt, float opacity, float saturate, float hue_deg);
void if_layer_set_backface_hidden(AmLayer *layer, bool hidden);
void if_layer_set_corner_radii(AmLayer *layer, float tl, float tr, float br, float bl);
void if_layer_set_drop_shadow(AmLayer *layer, float dx, float dy, float blur, uint32_t color);
void if_layer_set_filter_values(AmLayer *layer, float blur, float brightness, float contrast, float grayscale, float sepia, float invert_amt, float opacity, float saturate, float hue_deg);
void if_layer_set_mask_transform(AmLayer *layer, float offset_x, float offset_y, float scale_x, float scale_y);
void if_layer_set_overflow_hidden(AmLayer *layer, bool hidden);
void if_layer_set_perspective(AmLayer *layer, float distance);
void if_layer_set_perspective_origin(AmLayer *layer, float x, float y);
void if_layer_set_pointer_events(AmLayer *layer, bool enabled);
void if_layer_set_preserve_3d(AmLayer *layer, bool preserve);
int if_layer_set_transform_3d(AmLayer *layer, const float *m);

/* compress.zig */
int if_brotli_compress(const uint8_t *data, size_t len, uint8_t **out_ptr, size_t *out_len);
int if_brotli_decompress_with_dictionary(const uint8_t *data, size_t len, const uint8_t *dict, size_t dict_len, uint8_t **out_ptr, size_t *out_len);
int if_brotli_decompress_with_dictionary_into(const uint8_t *data, size_t len, const uint8_t *dict, size_t dict_len, uint8_t *out_buf, size_t out_cap);
int if_brotli_decompress_with_serialized_dictionary(const uint8_t *data, size_t len, const uint8_t *dict, size_t dict_len, uint8_t **out_ptr, size_t *out_len);
int if_brotli_decompress_with_serialized_dictionary_into(const uint8_t *data, size_t len, const uint8_t *dict, size_t dict_len, uint8_t *out_buf, size_t out_cap);
int if_compress_brotli(const uint8_t *data, size_t len, uint8_t **out_ptr, size_t *out_len);
int if_compress_deflate(const uint8_t *data, size_t len, uint8_t **out_ptr, size_t *out_len);
int if_compress_gzip(const uint8_t *data, size_t len, uint8_t **out_ptr, size_t *out_len);
int if_compress_zlib(const uint8_t *data, size_t len, uint8_t **out_ptr, size_t *out_len);
int if_compress_zstd(const uint8_t *data, size_t len, uint8_t **out_ptr, size_t *out_len);
int if_zstd_compress(const uint8_t *data, size_t len, uint8_t **out_ptr, size_t *out_len);
int if_zstd_decompress_with_dictionary(const uint8_t *data, size_t len, const uint8_t *dict_data, size_t dict_len, uint8_t **out_ptr, size_t *out_len);
int if_zstd_decompress_with_dictionary_into(const uint8_t *data, size_t len, const uint8_t *dict_data, size_t dict_len, uint8_t *out_buf, size_t out_cap);
int if_zstd_dictionary_id(const uint8_t *dict_data, size_t dict_len, uint32_t *out_id);

/* crypto.zig */
int if_aes_ctr_crypt(const uint8_t *key, size_t key_len, const uint8_t *counter, size_t counter_bits, const uint8_t *input, uint8_t *out, size_t len);
int if_ec_generate(int curve_id, uint8_t *priv_out, uint8_t *pub_out);
int if_ecdh(int curve_id, const uint8_t *priv_bytes, size_t priv_len, const uint8_t *peer, size_t peer_len, uint8_t *out);
int if_ecdsa_sign_der(int curve_id, const uint8_t *priv_bytes, size_t priv_len, const uint8_t *digest, size_t digest_len, uint8_t *out, size_t out_cap, size_t *out_len);
int if_ed25519_keypair(uint8_t *seed_out, uint8_t *pub_out);
int if_ed25519_public_from_seed(const uint8_t *seed, uint8_t *pub_out);
int if_ed25519_sign(const uint8_t *seed, const uint8_t *msg, size_t msg_len, uint8_t *sig_out, uint8_t *pub_out);
int if_ed25519_verify(const uint8_t *pubkey, const uint8_t *msg, size_t msg_len, const uint8_t *sig);
int if_pbkdf2(int alg, const uint8_t *password, size_t password_len, const uint8_t *salt, size_t salt_len, uint32_t iterations, uint8_t *out, size_t out_len);
int if_x448(const uint8_t *scalar, const uint8_t *point, uint8_t *out);
int if_x448_base(const uint8_t *scalar, uint8_t *out);

/* css_anim.zig */
int if_anim_color_to_space(uint32_t rgba, int space, float *out);
int if_anim_composite_value_ex(const IllcaKeyframes *keyframes_list, const IllcaAnimation *animations, const int *compositions, size_t count, const char *prop, float time_s, const IllcaAnimValue *base, IllcaAnimValue *out);
int if_anim_convert_color_css(const char *s, int space, float *out);
float if_anim_eval_linear(const IllcaAnimLinearStop *stops, size_t count, float progress);
int if_anim_interpolate_color_css(const char *a_css, const char *b_css, const char *method_css, float t, uint32_t *out_rgba);
int if_anim_interpolate_ex(const IllcaAnimValue *a, const IllcaAnimValue *b, float t, int space, int hue_method, IllcaAnimValue *out);
int if_anim_interpolate_for(const char *prop, const IllcaAnimValue *a, const IllcaAnimValue *b, float t, IllcaAnimValue *out);
bool if_anim_is_none(const IllcaAnimation *anim);
uint32_t if_anim_lerp_color_space(uint32_t a, uint32_t b, float t, int space, int hue_method);
int if_anim_longhands(const char *name, const char *duration, const char *delay, const char *timing, const char *iteration, const char *direction, const char *fill, const char *play_state, IllcaAnimation *out, size_t cap, size_t *out_len);
int if_anim_parse_animation_range(const char *s, float *out_start, float *out_end);
int if_anim_parse_animation_range_ex(const char *s, IllcaAnimRange *out);
int if_anim_parse_animation_range_ex2(const char *start_text, const char *end_text, IllcaAnimRangeEx *out);
void if_anim_set_viewport(float viewport_w, float viewport_h);
void if_anim_set_font_sizes(float font_size, float root_font_size);
int if_anim_parse_animation_timeline(const char *s, IllcaAnimTimeline *out);
int if_anim_parse_color_space(const char *s, int *out_space, int *out_hue_method);
int if_anim_parse_composition(const char *s, int *out, size_t cap, size_t *out_len);
int if_anim_parse_linear(const char *s, IllcaAnimLinearStop *out, size_t cap, size_t *out_len);
int if_anim_parse_transition_ex(const char *s, IllcaTransition *out, int *out_behavior);
int if_anim_parse_value_vars(const char *s, float font_size, float percent_basis, const IllcaAnimVarEntry *vars, size_t count, IllcaAnimValue *out);
float if_anim_range_progress(float progress, float range_start_pct, float range_end_pct);
int if_anim_render_sample(const char *css_text, const char *animation_text, float time_s, const IllcaAnimRenderProps *base, IllcaAnimRenderProps *out, bool *out_running);
int if_anim_resolve_vars(const char *s, const IllcaAnimVarEntry *vars, size_t count, uint8_t *out, size_t cap, size_t *out_len);
float if_anim_scroll_progress(float scroll_top, float scroll_height, float client_height);
int if_anim_scroll_progress_ex(float scroll_offset, float scrollport_size, float content_size, const IllcaAnimRange *range, float *out_progress, int *out_phase);
int if_anim_timeline_progress(const IllcaAnimTimeline *timeline, const IllcaAnimRange *range, float scroll_offset, float scrollport_size, float content_size, float subject_start, float subject_size, float *out_progress, int *out_phase);
bool if_anim_value_has_var(const char *s);
float if_anim_view_progress(float element_top, float element_height, float viewport_height);
int if_anim_view_progress_ex(const IllcaAnimViewGeom *geom, const IllcaAnimRange *range, float *out_progress, int *out_phase);
int if_anim_view_progress_ex2(const IllcaAnimViewGeom *geom, const IllcaAnimRangeEx *range, float *out_progress, int *out_phase);
int if_anim_scroll_progress_ex2(float scroll_offset, float scrollport_size, float content_size, const IllcaAnimRangeEx *range, float *out_progress, int *out_phase);
int if_anim_view_range_bounds(const IllcaAnimViewGeom *geom, int name, float *out_start, float *out_end);
bool if_transition_applies(const IllcaTransition *transition, const char *prop);
int if_transition_longhands(const char *property, const char *duration, const char *delay, const char *timing, const char *behavior, IllcaTransition *out, int *out_behaviors, size_t cap, size_t *out_len);
int if_transition_render_sample(const char *transition_text, const IllcaAnimRenderProps *from, const IllcaAnimRenderProps *to, float elapsed_s, IllcaAnimRenderProps *out);

/* css_grid.zig */
int if_align_base(int v);
bool if_align_is_safe(int v);
int if_align_resolve_overflow(int v, bool overflow);
int if_display_blockify(int display);
int if_display_info(int display, IllcaDisplayInfo *out);
int if_display_inlinify(int display);
int if_display_parse(const char *s, IllcaDisplayInfo *out);
float if_flex_auto_margin(void);
int if_flex_item_from_css(const char *flex_css, float flex_grow, float flex_shrink, float basis_px, float font_size, float percent_basis, float min_main, float max_main, float cross_size, float min_cross, float max_cross, float margin_main_start, float margin_main_end, float margin_cross_start, float margin_cross_end, int order, int align_self, float baseline, IllcaFlexItem *out);
int if_flex_params_from_css(float container_main, float container_cross, float gap_main, float gap_cross, int direction, int wrap, int justify_content, int align_content, int align_items, IllcaFlexParams *out, bool *out_is_row);
int if_flex_parse_flow(const char *s, int *out_direction, int *out_wrap);
int if_flex_rect_to_xy(const IllcaFlexRect *rect, bool is_row, float origin_x, float origin_y, float *out_x, float *out_y, float *out_w, float *out_h);
int if_grid_item_ext_from_css(const char *order_css, float baseline, float last_baseline, IllcaGridItemExt *out);
int if_grid_item_from_css(const char *grid_column, const char *grid_row, const char *grid_area, const char *template_areas, float content_w, float content_h, float width, float height, int justify_self, int align_self, IllcaGridItem *out);
int if_grid_layout_css_ex(const char *cols_css, const char *rows_css, float font_size, const IllcaGridItem *items, const IllcaGridItemExt *ext, size_t nitems, const IllcaGridParams *params, const IllcaGridParamsEx *params_ex, IllcaGridRect *out, float *col_sizes, size_t col_cap, float *row_sizes, size_t row_cap, size_t *out_ncols, size_t *out_nrows);
int if_grid_layout_css_implicit(const char *cols_css, const char *rows_css, const char *auto_cols_css, const char *auto_rows_css, float font_size, const IllcaGridItem *items, size_t nitems, const IllcaGridParams *params, IllcaGridRect *out, float *col_sizes, size_t col_cap, float *row_sizes, size_t row_cap, size_t *out_ncols, size_t *out_nrows);
int if_grid_layout_css_implicit_ex(const char *cols_css, const char *rows_css, const char *auto_cols_css, const char *auto_rows_css, float font_size, const IllcaGridItem *items, const IllcaGridItemExt *ext, size_t nitems, const IllcaGridParams *params, const IllcaGridParamsEx *params_ex, IllcaGridRect *out, float *col_sizes, size_t col_cap, float *row_sizes, size_t row_cap, size_t *out_ncols, size_t *out_nrows);
int if_grid_layout_ex(const IllcaGridTrack *cols, size_t ncols, const IllcaGridTrack *rows, size_t nrows, const IllcaGridItem *items, const IllcaGridItemExt *ext, size_t nitems, const IllcaGridParams *params, const IllcaGridParamsEx *params_ex, IllcaGridRect *out, float *col_sizes, size_t col_cap, float *row_sizes, size_t row_cap, size_t *out_ncols, size_t *out_nrows);
int if_grid_layout_full_css(const char *cols_css, const char *rows_css, const char *areas_css, float font_size, const IllcaGridItem *items, size_t nitems, const IllcaGridParams *params, IllcaGridRect *out, float *col_sizes, size_t col_cap, float *row_sizes, size_t row_cap, size_t *out_ncols, size_t *out_nrows);
int if_grid_layout_implicit(const IllcaGridTrack *cols, size_t ncols, const IllcaGridTrack *rows, size_t nrows, const IllcaGridTrack *auto_cols, size_t nauto_cols, const IllcaGridTrack *auto_rows, size_t nauto_rows, const IllcaGridItem *items, size_t nitems, const IllcaGridParams *params, IllcaGridRect *out, float *col_sizes, size_t col_cap, float *row_sizes, size_t row_cap, size_t *out_ncols, size_t *out_nrows);
int if_grid_masonry_layout_css_ex(const char *tracks_css, float font_size, const IllcaGridItem *items, const IllcaGridItemExt *ext, size_t nitems, const IllcaGridParams *params, const IllcaGridParamsEx *params_ex, int axis, IllcaGridRect *out, float *track_sizes, size_t track_cap, size_t *out_ntracks, float *out_cross_total);
int if_grid_masonry_layout_ex(const IllcaGridTrack *tracks, size_t ntracks, const IllcaGridItem *items, const IllcaGridItemExt *ext, size_t nitems, const IllcaGridParams *params, const IllcaGridParamsEx *params_ex, int axis, IllcaGridRect *out, float *track_sizes, size_t track_cap, size_t *out_ntracks, float *out_cross_total);
int if_grid_params_ex_from_css(const char *direction_css, IllcaGridParamsEx *out);
int if_grid_params_from_css(float container_w, float container_h, const char *gap_css, const char *row_gap_css, const char *column_gap_css, float font_size, int justify_content, int align_content, int justify_items, int align_items, const char *auto_flow_css, IllcaGridParams *out);
int if_grid_parse_direction(const char *s, int *out_direction);
int if_grid_parse_order(const char *s, int *out_order);
int if_grid_parse_placement_named(const char *s, const IllcaGridNamedLine *lines, size_t count, int *out_start, int *out_span, int *out_end);
float if_grid_subgrid_gap(float parent_gap, float own_gap, bool has_own);
int if_grid_subgrid_layout(const float *col_parent_sizes, size_t col_parent_count, float col_gap, int col_start_line, int col_span, const float *row_parent_sizes, size_t row_parent_count, float row_gap, int row_start_line, int row_span, const IllcaGridItem *items, size_t nitems, const IllcaGridParams *params, IllcaGridRect *out, float *col_sizes, size_t col_cap, float *row_sizes, size_t row_cap, size_t *out_ncols, size_t *out_nrows);
int if_table_cell_from_css(int row, int col, int row_span, int col_span, float min_w, float max_w, const char *width_css, const char *height_css, float font_size, float content_h, IllcaTableCell *out);

/* ext.zig */
int if_ext_clear_locale_source_for(const IllcaExtManifest *manifest);
size_t if_ext_locale_source_count(void);
int if_ext_set_locale_source_for(const IllcaExtManifest *manifest, const char *ext_dir, const char *locale);

/* font.zig */
int if_font_aat_feature_settings(const IllcaFont *font, uint32_t feature_type, uint32_t *out_settings, uint32_t *out_name_ids, size_t cap, size_t *out_len);
int if_font_aat_features(const IllcaFont *font, IllcaAatFeature *out, size_t cap, size_t *out_len);
int if_font_anchor_point(const IllcaFont *font, uint32_t glyph_id, float size, float *out_x, float *out_y);
int if_font_apply_variation_settings(IllcaFont *font, const char *css);
int if_font_bitmap_strikes(const IllcaFont *font, uint32_t *out_ppem, size_t cap, size_t *out_len, int *out_kind);
int if_font_choose_strike(const IllcaFont *font, float size, uint32_t *out_ppem);
size_t if_font_collection_face_count(const uint8_t *data, size_t len);
int if_font_color_bitmap_scaled(const IllcaFont *font, uint32_t glyph_id, float size, IllcaColorBitmap *out);
int if_font_sbix_info(const IllcaFont *font, uint32_t *out_strikes, uint32_t *out_min_ppem, uint32_t *out_max_ppem);
int if_font_sbix_graphic_counts(const IllcaFont *font, uint32_t *out_png, uint32_t *out_jpg, uint32_t *out_tiff, uint32_t *out_dupe, uint32_t *out_other, uint32_t *out_empty);
int if_font_sbix_glyph_info(const IllcaFont *font, uint32_t glyph_id, uint32_t ppem, uint32_t *out_tag, uint32_t *out_len, int *out_left, int *out_top, uint32_t *out_strike_ppem, uint32_t *out_head);
int if_font_sbix_other_tag(const IllcaFont *font, uint32_t *out_tag, uint32_t *out_count);
int if_font_sbix_glyph_head(const IllcaFont *font, uint32_t glyph_id, uint32_t ppem, unsigned char *buf, size_t cap, uint32_t *out_len);
int if_font_sbix_emj1_scan(const IllcaFont *font, uint32_t glyph_id, uint32_t ppem, uint32_t *out_first_magic, uint32_t *out_first_offset, uint32_t *out_block_count);
int if_font_sbix_emj1_block_fields(const IllcaFont *font, uint32_t glyph_id, uint32_t ppem, uint32_t *out_fields, size_t cap);
int if_font_sbix_emj1_bvx2_probe(const IllcaFont *font, uint32_t glyph_id, uint32_t ppem, uint32_t *out_mask);
int if_font_sbix_emj1_offsets(const IllcaFont *font, uint32_t glyph_id, uint32_t ppem, uint32_t *out_offsets, uint32_t *out_magics, size_t cap, uint32_t *out_count);
int if_font_sbix_emj1_bvx2_packed_probe(const IllcaFont *font, uint32_t glyph_id, uint32_t ppem, uint32_t *out_fields, size_t cap, uint32_t *out_mask);
size_t if_font_face_count(const IllcaFont *font);
bool if_font_face_matches(const IllcaFontFaceRule *rule, const char *family, int weight, int style, float stretch_percent, uint32_t codepoint);
int if_font_face_select(const IllcaFontFaceRule *rules, size_t count, const char *families_css, int weight, int style, float stretch_percent, uint32_t codepoint, size_t *out_index);
bool if_font_has_feature(const IllcaFont *font, bool is_gpos, uint32_t script_tag, uint32_t feature_tag);
bool if_font_has_vertical(const IllcaFont *font);
bool if_font_is_variable(const IllcaFont *font);
int if_font_kerx(const IllcaFont *font, uint32_t left_glyph, uint32_t right_glyph, float size, bool vertical, float *out_adjust);
int if_font_morx_apply(const IllcaFont *font, const uint32_t *features, size_t feature_count, bool vertical, uint32_t *glyphs, size_t count, size_t cap, size_t *out_count);
int if_font_mvar_delta(const IllcaFont *font, uint32_t tag, float *out_delta);
int if_font_mvar_tags(const IllcaFont *font, uint32_t *out, size_t cap, size_t *out_len);
int if_font_named_instance(const IllcaFont *font, size_t index, uint32_t *out_name_id, float *out_coords, size_t coord_cap, uint32_t *out_ps_name_id);
size_t if_font_named_instance_count(const IllcaFont *font);
int if_font_ot_apply(const IllcaFont *font, bool is_gpos, uint32_t script_tag, uint32_t lang_tag, const uint32_t *features, size_t feature_count, IllcaOtGlyph *glyphs, size_t count, size_t cap, size_t *out_count, uint32_t *out_applied);
int if_font_parse_family_list(const char *css, uint8_t (*out)[128], size_t cap, size_t *out_len);
int if_font_parse_font_face(const char *css, IllcaFontFaceRule *out, size_t cap, size_t *out_len);
int if_font_parse_shorthand(const char *css, float parent_size, int *out_style, int *out_weight, float *out_size, float *out_line_height, uint8_t *out_family, size_t family_cap);
int if_font_rasterize_glyph_ex(const IllcaFont *font, uint32_t glyph_id, float size, int flags, float bold_strength, float oblique_deg, IllcaGlyphBitmap *out);
void if_font_reset_variations(IllcaFont *font);
int if_font_set_synthesis(IllcaFont *font, float bold_strength, float oblique_deg);
int if_font_set_variation(IllcaFont *font, uint32_t tag, float value);
int if_font_set_variations(IllcaFont *font, const uint32_t *tags, const float *values, size_t count);
int if_font_stat_axes(const IllcaFont *font, IllcaStatAxis *out, size_t cap, size_t *out_len, uint32_t *out_elided_name_id);
int if_font_stat_values(const IllcaFont *font, IllcaStatValue *out, size_t cap, size_t *out_len);
float if_font_stretch_from_css(const char *text);
int if_font_style_from_css(const char *text, float *out_oblique_deg);
int if_font_svg_glyph_ex(const IllcaFont *font, uint32_t glyph_id, uint8_t **out_data, size_t *out_len, bool *out_is_gzip);
int if_font_synthesis_plan(const IllcaFont *font, int desired_weight, int desired_style, float desired_oblique_deg, bool want_small_caps, bool allow_weight, bool allow_style, bool allow_small_caps, IllcaSynthesisPlan *out);
bool if_font_table_present(const IllcaFont *font, uint32_t tag);
int if_font_tracking(const IllcaFont *font, float track, float size, bool vertical, float *out_adjust);
int if_font_variation_axes(const IllcaFont *font, IllcaVarAxis *out, size_t cap, size_t *out_len);
size_t if_font_variation_axis_count(const IllcaFont *font);
int if_font_variation_coords(const IllcaFont *font, float *out, size_t cap, size_t *out_len);
float if_font_vertical_advance(const IllcaFont *font, uint32_t glyph_id, float size);
int if_font_vertical_glyph(const IllcaFont *font, uint32_t glyph_id, uint32_t *out_glyph);
int if_font_vertical_metrics(const IllcaFont *font, uint32_t glyph_id, float size, IllcaVerticalMetrics *out);
int if_font_weight_from_css(const char *text, int inherited);

/* gc.zig */

/* html.zig */
IllcaNode *if_dom_active_element(IllcaNode *root_in);
IllcaNode *if_dom_adopt_node(IllcaDocument *old_doc, IllcaDocument *new_doc, IllcaNode *node);
IllcaNode *if_dom_adopt_node_ex(IllcaDocument *doc, IllcaNode *node, int *out_err);
int if_dom_after_nodes(IllcaDocument *doc, IllcaNode *node, IllcaNode *const *nodes, size_t count);
int if_dom_append_child_checked(IllcaNode *parent, IllcaNode *child);
int if_dom_append_nodes(IllcaDocument *doc, IllcaNode *parent, IllcaNode *const *nodes, size_t count);
int if_dom_assigned_elements(IllcaNode *slot, bool flatten, IllcaNodeList *out);
void *if_dom_attach_internals(IllcaDocument *doc, IllcaNode *host, bool form_associated);
IllcaNode *if_dom_attach_shadow_ex(IllcaDocument *doc, IllcaNode *host, int mode, bool delegates_focus, bool clonable, bool serializable, bool manual_assign);
int if_dom_attr_namespace(const IllcaNode *node);
IllcaNode *if_dom_attr_owner_element(const IllcaNode *node);
int if_dom_attr_set_value(IllcaDocument *doc, IllcaNode *node, const char *value);
int if_dom_attr_value(const IllcaNode *node, IllcaBuf *out);
size_t if_dom_attribute_count(const IllcaNode *node);
int if_dom_attribute_name_at(const IllcaNode *node, size_t index, IllcaBuf *out);
int if_dom_attribute_namespace_at(const IllcaNode *node, size_t index);
int if_dom_attribute_value_at(const IllcaNode *node, size_t index, IllcaBuf *out);
IllcaNode * if_dom_autofocus(IllcaNode *root_in, IllcaEventDescriptorList *out_events);
int if_dom_before_nodes(IllcaDocument *doc, IllcaNode *node, IllcaNode *const *nodes, size_t count);
int if_dom_blur(IllcaNode *node, IllcaEventDescriptorList *out_events);
size_t if_dom_byte_to_utf16_offset(const char *text, size_t byte_offset);
int if_dom_character_data_append(IllcaDocument *doc, IllcaNode *node, const char *text);
int if_dom_character_data_delete(IllcaDocument *doc, IllcaNode *node, size_t offset, size_t count);
int if_dom_character_data_insert(IllcaDocument *doc, IllcaNode *node, size_t offset, const char *text);
size_t if_dom_character_data_length(const IllcaNode *node);
int if_dom_character_data_replace(IllcaDocument *doc, IllcaNode *node, size_t offset, size_t count, const char *text);
int if_dom_character_data_set(IllcaDocument *doc, IllcaNode *node, const char *text);
int if_dom_character_data_substring(const IllcaNode *node, size_t offset, size_t count, IllcaBuf *out);
bool if_dom_check_validity(IllcaNode *node, IllcaEventDescriptorList *out_events);
IllcaNode *if_dom_child_at(const IllcaNode *node, size_t index);
size_t if_dom_child_count(const IllcaNode *node);
size_t if_dom_child_element_count(const IllcaNode *node);
int if_dom_child_nodes(IllcaNode *node, IllcaNodeList *out);
int if_dom_children(IllcaNode *node, IllcaNodeList *out);
IllcaDomTokenList * if_dom_class_list(IllcaDocument *doc, IllcaNode *node);
int if_dom_click_activation(IllcaDocument *doc, IllcaNode *node, IllcaActivationPlan *out_plan, IllcaEventDescriptorList *out_events);
IllcaNode *if_dom_closest(IllcaNode *node, const char *selector, int *out_err);
void if_dom_collection_destroy(IllcaDomCollection *coll);
IllcaNode * if_dom_collection_item(IllcaDomCollection *coll, size_t index);
size_t if_dom_collection_length(IllcaDomCollection *coll);
IllcaNode * if_dom_collection_named_item(IllcaDomCollection *coll, const char *name);
IllcaDomCollection * if_dom_collection_new(int kind, IllcaDocument *doc, IllcaNode *root, const char *arg, int ns);
int if_dom_collection_to_list(IllcaDomCollection *coll, IllcaNodeList *out);
int if_dom_compare_document_position(const IllcaNode *a, const IllcaNode *b);
bool if_dom_contains(const IllcaNode *ancestor, const IllcaNode *node);
bool if_dom_control_dirty(IllcaNode *node);
bool if_dom_control_indeterminate(IllcaNode *node);
int if_dom_control_set_custom_validity(IllcaDocument *doc, IllcaNode *node, const char *message);
int if_dom_control_set_indeterminate(IllcaDocument *doc, IllcaNode *node, bool value);
int if_dom_control_set_value_user(IllcaDocument *doc, IllcaNode *node, const char *value);
IllcaNode *if_dom_create_attribute(IllcaDocument *doc, const char *name, int *out_err);
IllcaNode *if_dom_create_attribute_ns(IllcaDocument *doc, int ns, const char *qualified, int *out_err);
IllcaNode *if_dom_create_cdata_section(IllcaDocument *doc, const char *data, int *out_err);
IllcaDocument *if_dom_create_document(int ns, const char *qualified, IllcaNode *doctype, int *out_err);
IllcaNode *if_dom_create_document_type(IllcaDocument *doc, const char *qualified, const char *public_id, const char *system_id, int *out_err);
IllcaNode *if_dom_create_element_ex(IllcaDocument *doc, const char *tag, int *out_err);
IllcaNode *if_dom_create_element_ns_ex(IllcaDocument *doc, int ns, const char *qualified, int *out_err);
IllcaNode *if_dom_create_processing_instruction(IllcaDocument *doc, const char *target, const char *data, int *out_err);
int if_dom_custom_element_mark(IllcaDocument *doc, IllcaNode *node, int state);
int if_dom_custom_element_register(IllcaDocument *doc, IllcaNode *node);
int if_dom_custom_element_state(IllcaNode *node);
int if_dom_custom_element_upgraded(IllcaDocument *doc, IllcaNode *node);
int if_dom_custom_elements_define(IllcaDocument *doc, const char *name, const char *const *observed, size_t observed_count, bool form_associated);
bool if_dom_custom_elements_is_defined(IllcaDocument *doc, const char *name);
int if_dom_custom_elements_upgrade(IllcaDocument *doc, IllcaNode *root);
size_t if_dom_dataset_count(const IllcaNode *node);
int if_dom_dataset_get(const IllcaNode *node, const char *prop, IllcaBuf *out, bool *found);
bool if_dom_dataset_has(const IllcaNode *node, const char *prop);
int if_dom_dataset_key_at(const IllcaNode *node, size_t index, IllcaBuf *out, bool *found);
int if_dom_dataset_remove(IllcaDocument *doc, IllcaNode *node, const char *prop);
int if_dom_dataset_set(IllcaDocument *doc, IllcaNode *node, const char *prop, const char *value);
IllcaNode *if_dom_deep_active_element(void);
IllcaNode *if_dom_document_body(IllcaDocument *doc);
IllcaNode *if_dom_document_doctype(IllcaDocument *doc);
IllcaNode *if_dom_document_element(IllcaDocument *doc);
IllcaNode *if_dom_document_head(IllcaDocument *doc);
int if_dom_err_invalid_state(void);
const char *if_dom_error_name(int code);
int if_dom_error_legacy_code(int code);
int if_dom_error_code_for_name(const char *name);
bool if_dom_event_bubbles_default(const char *event_type);
bool if_dom_event_cancelable_default(const char *event_type);
bool if_dom_event_composed_default(const char *event_type);
int if_dom_event_defaults(const char *event_type, IllcaEventDefaults *out);
int if_dom_event_path(IllcaNode *target, bool composed, IllcaNodeList *out);
int if_dom_event_propagation_plan(IllcaNode *target, IllcaNode *related_target, bool bubbles, bool composed, IllcaPropagationPlan *out);
IllcaNode *if_dom_event_retarget(const IllcaNode *target, const IllcaNode *listener);
bool if_dom_file_accepts(const char *accept, const char *name, const char *mime);
const uint8_t *if_dom_file_data(void *handle, size_t *out_len);
int64_t if_dom_file_last_modified(void *handle);
const char *if_dom_file_name(void *handle);
void *if_dom_file_new(const char *name, const char *mime, const uint8_t *data, size_t len, int64_t last_modified);
void if_dom_file_release(void *handle);
void if_dom_file_retain(void *handle);
size_t if_dom_file_size(void *handle);
const char *if_dom_file_type(void *handle);
IllcaNode *if_dom_first_element_child(const IllcaNode *node);
int if_dom_focus(IllcaNode *node, const IllcaFocusOptions *options, IllcaEventDescriptorList *out_events);
size_t if_dom_focus_events_pending(void);
int if_dom_focus_events_take(IllcaEventDescriptorList *out);
IllcaNode * if_dom_focus_next(IllcaNode *root_in, bool forward, IllcaEventDescriptorList *out_events);
int if_dom_focus_style_refresh(IllcaEventDescriptorList *out_events);
void if_dom_form_associations_refresh(void);
void if_dom_form_callback_list_free(IllcaFormCallbackList *list);
size_t if_dom_form_callbacks_pending(void);
int if_dom_form_callbacks_take(IllcaFormCallbackList *out);
const char *if_dom_get_attr_ns(const IllcaNode *node, int ns, const char *local_name);
IllcaNode *if_dom_get_attribute_node(IllcaDocument *doc, IllcaNode *node, const char *name);
IllcaNode *if_dom_get_attribute_node_ns(IllcaDocument *doc, IllcaNode *node, int ns, const char *local);
int if_dom_get_elements_by_class_name(IllcaNode *root, const char *classes, IllcaNodeList *out);
int if_dom_get_elements_by_name(IllcaNode *root, const char *name, IllcaNodeList *out);
int if_dom_get_elements_by_tag_name(IllcaNode *root, const char *tag, IllcaNodeList *out);
int if_dom_get_elements_by_tag_name_ns(IllcaNode *root, int ns, const char *local, IllcaNodeList *out);
void *if_dom_get_internals(IllcaNode *host);
IllcaNode *if_dom_get_root_node(const IllcaNode *node, bool composed);
bool if_dom_has_attr_ns(const IllcaNode *node, int ns, const char *local_name);
bool if_dom_has_attributes(const IllcaNode *node);
bool if_dom_has_child_nodes(const IllcaNode *node);
bool if_dom_has_focus(IllcaNode *root_in);
int if_dom_iframe_attach_children(IllcaNode *node);
int if_dom_iframe_load_document(IllcaDocument *doc, IllcaNode *node, const uint8_t *html, size_t len);
int if_dom_iframe_plan(const IllcaNode *node, IllcaIframePlan *out_plan, IllcaBuf *out_html, IllcaBuf *out_url);
void if_dom_image_submit_clear(IllcaNode *node);
int if_dom_image_submit_get(IllcaNode *node, int *out_x, int *out_y);
int if_dom_image_submit_set(IllcaDocument *doc, IllcaNode *node, int x, int y);
IllcaNode *if_dom_import_node_ex(IllcaDocument *doc, IllcaNode *node, bool deep, int *out_err);
int if_dom_inner_text(IllcaNode *node, IllcaBuf *out);
int if_dom_input_clear_files(IllcaDocument *doc, IllcaNode *node);
void *if_dom_input_file_at(IllcaNode *node, size_t index);
size_t if_dom_input_files_count(IllcaNode *node);
int if_dom_input_set_files(IllcaDocument *doc, IllcaNode *node, void *const *files, size_t count);
int if_dom_insert_adjacent_element(IllcaNode *node, const char *position, IllcaNode *element, IllcaNode **out_inserted, int *out_err);
int if_dom_insert_adjacent_text(IllcaDocument *doc, IllcaNode *node, const char *position, const char *text);
int if_dom_insert_before_checked(IllcaNode *parent, IllcaNode *child, IllcaNode *ref);
bool if_dom_internals_check_validity(void *handle, IllcaEventDescriptorList *out_events);
IllcaNode *if_dom_internals_form(void *handle);
size_t if_dom_internals_form_entries_count(void *handle, int which);
int if_dom_internals_form_entry_at(void *handle, int which, size_t index, const char **out_name, const char **out_value, void **out_file);
void *if_dom_internals_form_file(void *handle, int which);
int if_dom_internals_form_state_kind(void *handle);
const char *if_dom_internals_form_text(void *handle, int which);
int if_dom_internals_form_value_kind(void *handle);
const char *if_dom_internals_get_aria(void *handle, const char *name);
IllcaNode *if_dom_internals_host(void *handle);
int if_dom_internals_queue_state_restore(void *handle);
bool if_dom_internals_report_validity(void *handle, IllcaEventDescriptorList *out_events, IllcaEventDescriptorList *out_focus_events);
int if_dom_internals_set_aria(void *handle, const char *name, const char *value);
int if_dom_internals_set_form_state(void *handle, int kind, const char *text, void *file, const IllcaFormValueEntryIn *pairs, size_t count);
int if_dom_internals_set_form_value(void *handle, int kind, const char *text, void *file, const IllcaFormValueEntryIn *pairs, size_t count);
int if_dom_internals_set_validity(void *handle, uint32_t flags, const char *message, IllcaNode *anchor);
IllcaNode *if_dom_internals_shadow_root(void *handle);
int if_dom_internals_state_add(void *handle, const char *name);
const char *if_dom_internals_state_at(void *handle, size_t index);
void if_dom_internals_state_clear(void *handle);
size_t if_dom_internals_state_count(void *handle);
bool if_dom_internals_state_delete(void *handle, const char *name);
bool if_dom_internals_state_has(void *handle, const char *name);
uint32_t if_dom_internals_validity_flags(void *handle);
const char *if_dom_internals_validity_message(void *handle);
bool if_dom_internals_will_validate(void *handle);
bool if_dom_is_connected(const IllcaNode *node);
bool if_dom_is_default_namespace(IllcaNode *node, const char *uri);
bool if_dom_is_equal_node(IllcaNode *a, IllcaNode *b);
bool if_dom_is_focusable(IllcaNode *node);
bool if_dom_is_form_associated(IllcaNode *node);
bool if_dom_is_rendered(IllcaNode *node);
bool if_dom_is_same_node(const IllcaNode *a, const IllcaNode *b);
bool if_dom_is_sequentially_focusable(IllcaNode *node);
IllcaNode *if_dom_labeled_control(IllcaNode *label);
int if_dom_labels(IllcaNode *node, IllcaNodeList *out);
IllcaNode *if_dom_last_element_child(const IllcaNode *node);
int if_dom_local_name(const IllcaNode *node, IllcaBuf *out);
int if_dom_lookup_namespace_uri(IllcaNode *node, const char *prefix, IllcaBuf *out, bool *found);
int if_dom_lookup_prefix(IllcaNode *node, const char *uri, IllcaBuf *out, bool *found);
int if_dom_matches_ex(IllcaNode *node, const char *selector, bool *out_matched);
bool if_dom_matches_scoped(IllcaNode *node, const char *selector, IllcaNode *scope);
IllcaNode *if_dom_named_node_map_get(IllcaDocument *doc, IllcaNode *node, const char *name);
IllcaNode *if_dom_named_node_map_get_ns(IllcaDocument *doc, IllcaNode *node, int ns, const char *local);
IllcaNode *if_dom_named_node_map_item(IllcaDocument *doc, IllcaNode *node, size_t index);
int if_dom_named_node_map_remove(IllcaDocument *doc, IllcaNode *node, const char *name, IllcaNode **out_removed);
int if_dom_named_node_map_remove_ns(IllcaDocument *doc, IllcaNode *node, int ns, const char *local, IllcaNode **out_removed);
int if_dom_named_node_map_set(IllcaDocument *doc, IllcaNode *node, IllcaNode *attr, IllcaNode **out_old);
int if_dom_named_node_map_set_ns(IllcaDocument *doc, IllcaNode *node, IllcaNode *attr, IllcaNode **out_old);
int if_dom_namespace_code(const char *uri);
int if_dom_namespace_uri(int code, IllcaBuf *out, bool *has_uri);
IllcaNode *if_dom_next_element_sibling(const IllcaNode *node);
IllcaDocument *if_dom_node_document(const IllcaNode *node);
int if_dom_node_index(const IllcaNode *node);
void if_dom_node_iterator_destroy(IllcaDomNodeIterator *iter);
void if_dom_node_iterator_detach(IllcaDomNodeIterator *iter);
IllcaDomNodeIterator * if_dom_node_iterator_new(IllcaNode *root, uint32_t what_to_show, int (*filter)(void *ud, IllcaNode *node), void *filter_ud);
IllcaNode * if_dom_node_iterator_next_node(IllcaDomNodeIterator *iter);
bool if_dom_node_iterator_pointer_before(IllcaDomNodeIterator *iter);
IllcaNode * if_dom_node_iterator_previous_node(IllcaDomNodeIterator *iter);
IllcaNode * if_dom_node_iterator_reference(IllcaDomNodeIterator *iter);
int if_dom_node_name(const IllcaNode *node, IllcaBuf *out);
int if_dom_node_type_spec(const IllcaNode *node);
int if_dom_node_value(const IllcaNode *node, IllcaBuf *out, bool *has_value);
int if_dom_normalize(IllcaDocument *doc, IllcaNode *node);
IllcaDocument *if_dom_owner_document(const IllcaNode *node);
IllcaNode *if_dom_parent_element(const IllcaNode *node);
int if_dom_prefix(const IllcaNode *node, IllcaBuf *out);
int if_dom_prepend_nodes(IllcaDocument *doc, IllcaNode *parent, IllcaNode *const *nodes, size_t count);
IllcaNode *if_dom_previous_element_sibling(const IllcaNode *node);
void if_dom_propagation_plan_free(IllcaPropagationPlan *plan);
int if_dom_pseudo_box_create(IllcaDocument *doc, IllcaNode *host, const char *kind, const char *content_css, const IllcaPseudoCounter *counters, size_t counter_count, IllcaNode **out_node);
int if_dom_pseudo_content(const IllcaNode *host, const char *content_css, const IllcaPseudoCounter *counters, size_t counter_count, IllcaBuf *out_text, IllcaBuf *out_image_url);
bool if_dom_pseudo_kind(const IllcaNode *node, uint8_t *out, size_t cap);
int if_dom_query_selector_all_ex(IllcaNode *root, const char *selector, IllcaNodeList *out);
int if_dom_query_selector_ex(IllcaNode *root, const char *selector, IllcaNode **out_node);
IllcaDomRange * if_dom_range_clone(IllcaDomRange *range);
int if_dom_range_clone_contents(IllcaDomRange *range, IllcaNode **out_fragment);
void if_dom_range_collapse(IllcaDomRange *range, bool to_start);
bool if_dom_range_collapsed(IllcaDomRange *range);
IllcaNode * if_dom_range_common_ancestor(IllcaDomRange *range);
int if_dom_range_compare_boundary_points(IllcaDomRange *range, int how, IllcaDomRange *other, int *out);
int if_dom_range_compare_point(IllcaDomRange *range, IllcaNode *node, size_t offset, int *out);
int if_dom_range_create_contextual_fragment(IllcaDomRange *range, const uint8_t *html, size_t len, IllcaNode **out_fragment);
int if_dom_range_delete_contents(IllcaDomRange *range);
void if_dom_range_destroy(IllcaDomRange *range);
void if_dom_range_detach(IllcaDomRange *range);
IllcaNode * if_dom_range_end_node(IllcaDomRange *range);
size_t if_dom_range_end_offset(IllcaDomRange *range);
int if_dom_range_extract_contents(IllcaDomRange *range, IllcaNode **out_fragment);
int if_dom_range_insert_node(IllcaDomRange *range, IllcaNode *node);
int if_dom_range_intersects_node(IllcaDomRange *range, IllcaNode *node, bool *out);
int if_dom_range_is_point_in_range(IllcaDomRange *range, IllcaNode *node, size_t offset, bool *out);
IllcaDomRange * if_dom_range_new(IllcaDocument *doc);
int if_dom_range_select_node(IllcaDomRange *range, IllcaNode *node);
int if_dom_range_select_node_contents(IllcaDomRange *range, IllcaNode *node);
int if_dom_range_set_end(IllcaDomRange *range, IllcaNode *node, size_t offset);
int if_dom_range_set_end_after(IllcaDomRange *range, IllcaNode *node);
int if_dom_range_set_end_before(IllcaDomRange *range, IllcaNode *node);
int if_dom_range_set_start(IllcaDomRange *range, IllcaNode *node, size_t offset);
int if_dom_range_set_start_after(IllcaDomRange *range, IllcaNode *node);
int if_dom_range_set_start_before(IllcaDomRange *range, IllcaNode *node);
IllcaNode * if_dom_range_start_node(IllcaDomRange *range);
size_t if_dom_range_start_offset(IllcaDomRange *range);
int if_dom_range_surround_contents(IllcaDomRange *range, IllcaNode *new_parent);
int if_dom_range_to_string(IllcaDomRange *range, IllcaBuf *out);
int if_dom_reaction_enqueue(IllcaDocument *doc, IllcaNode *node, int kind, const char *name, const char *old_value, const char *new_value, int ns, IllcaNode *form, bool disabled);
void if_dom_reaction_list_free(IllcaReactionList *list);
size_t if_dom_reactions_begin(void);
size_t if_dom_reactions_depth(void);
size_t if_dom_reactions_end(void);
size_t if_dom_reactions_pending(void);
size_t if_dom_reactions_pending_for_doc(IllcaDocument *doc);
int if_dom_reactions_take(IllcaReactionList *out);
int if_dom_reactions_take_for_doc(IllcaDocument *doc, IllcaReactionList *out);
int if_dom_remove_attr_ns(IllcaDocument *doc, IllcaNode *node, int ns, const char *local_name);
int if_dom_remove_attribute_ex(IllcaDocument *doc, IllcaNode *node, const char *name);
int if_dom_remove_attribute_node(IllcaDocument *doc, IllcaNode *node, IllcaNode *attr);
int if_dom_remove_child_checked(IllcaNode *parent, IllcaNode *child);
int if_dom_replace_child_checked(IllcaNode *parent, IllcaNode *new_child, IllcaNode *old_child);
int if_dom_replace_children(IllcaDocument *doc, IllcaNode *parent, IllcaNode *const *nodes, size_t count);
int if_dom_replace_with_nodes(IllcaDocument *doc, IllcaNode *node, IllcaNode *const *nodes, size_t count);
int if_dom_selection_add_range(IllcaDomSelection *sel, IllcaDomRange *range);
IllcaNode * if_dom_selection_anchor_node(IllcaDomSelection *sel);
size_t if_dom_selection_anchor_offset(IllcaDomSelection *sel);
bool if_dom_selection_change_pending(IllcaDocument *doc);
bool if_dom_selection_change_take(IllcaDocument *doc);
int if_dom_selection_collapse(IllcaDomSelection *sel, IllcaNode *node, size_t offset);
int if_dom_selection_collapse_to_end(IllcaDomSelection *sel);
int if_dom_selection_collapse_to_start(IllcaDomSelection *sel);
bool if_dom_selection_contains_node(IllcaDomSelection *sel, IllcaNode *node, bool partly);
int if_dom_selection_delete_from_document(IllcaDomSelection *sel);
int if_dom_selection_extend(IllcaDomSelection *sel, IllcaNode *node, size_t offset);
IllcaNode * if_dom_selection_focus_node(IllcaDomSelection *sel);
size_t if_dom_selection_focus_offset(IllcaDomSelection *sel);
IllcaDomSelection * if_dom_selection_for_doc(IllcaDocument *doc);
IllcaDomRange * if_dom_selection_get_range_at(IllcaDomSelection *sel, size_t index, int *out_err);
bool if_dom_selection_is_collapsed(IllcaDomSelection *sel);
int if_dom_selection_modify(IllcaDomSelection *sel, const char *alter, const char *direction, const char *granularity);
size_t if_dom_selection_range_count(IllcaDomSelection *sel);
void if_dom_selection_remove_all_ranges(IllcaDomSelection *sel);
void if_dom_selection_remove_range(IllcaDomSelection *sel, IllcaDomRange *range);
int if_dom_selection_select_all_children(IllcaDomSelection *sel, IllcaNode *node);
int if_dom_selection_set_base_and_extent(IllcaDomSelection *sel, IllcaNode *anchor_node, size_t anchor_offset, IllcaNode *focus_node, size_t focus_offset);
int if_dom_selection_to_string(IllcaDomSelection *sel, IllcaBuf *out);
int if_dom_selection_type(IllcaDomSelection *sel, IllcaBuf *out);
bool if_dom_selector_valid(const char *selector);
int if_dom_sequential_focus_order(IllcaNode *root_in, IllcaNodeList *out);
int if_dom_set_attr_ns(IllcaDocument *doc, IllcaNode *node, int ns, const char *qualified_name, const char *value);
int if_dom_set_attribute_ex(IllcaDocument *doc, IllcaNode *node, const char *name, const char *value);
int if_dom_set_attribute_node(IllcaDocument *doc, IllcaNode *node, IllcaNode *attr, IllcaNode **out_old);
int if_dom_set_inner_text(IllcaDocument *doc, IllcaNode *node, const char *text);
int if_dom_set_node_value(IllcaDocument *doc, IllcaNode *node, const char *value);
int if_dom_shadow_info(const IllcaNode *root_or_host, IllcaShadowInfo *out);
int if_dom_slot_assign(IllcaNode *slot, IllcaNode *const *nodes, size_t count);
size_t if_dom_slotchange_pending(void);
size_t if_dom_slotchange_pending_for_doc(IllcaDocument *doc);
int if_dom_slotchange_take(IllcaNodeList *out);
int if_dom_slotchange_take_descriptors(IllcaEventDescriptorList *out);
int if_dom_slotchange_take_descriptors_for_doc(IllcaDocument *doc, IllcaEventDescriptorList *out);
int if_dom_slotchange_take_for_doc(IllcaDocument *doc, IllcaNodeList *out);
int if_dom_split_text(IllcaDocument *doc, IllcaNode *node, size_t offset, IllcaNode **out_new);
int if_dom_tab_index(IllcaNode *node);
int if_dom_tag_name(const IllcaNode *node, IllcaBuf *out);
int if_dom_toggle_attr(IllcaDocument *doc, IllcaNode *node, const char *name, int force, bool *out_present);
int if_dom_toggle_attribute_ex(IllcaDocument *doc, IllcaNode *node, const char *name, int force, bool *out_present);
int if_dom_token_list_add(IllcaDomTokenList *list, const char *const *tokens, size_t count);
bool if_dom_token_list_contains(IllcaDomTokenList *list, const char *token);
bool if_dom_token_list_detached(IllcaDomTokenList *list);
bool if_dom_collection_detached(IllcaDomCollection *coll);
void if_dom_token_list_destroy(IllcaDomTokenList *list);
int if_dom_token_list_item(IllcaDomTokenList *list, size_t index, IllcaBuf *out, bool *found);
size_t if_dom_token_list_length(IllcaDomTokenList *list);
IllcaDomTokenList * if_dom_token_list_new(IllcaDocument *doc, IllcaNode *node, const char *attr_name);
int if_dom_token_list_remove(IllcaDomTokenList *list, const char *const *tokens, size_t count);
int if_dom_token_list_replace(IllcaDomTokenList *list, const char *old_token, const char *new_token, bool *out_replaced);
int if_dom_token_list_set_value(IllcaDomTokenList *list, const char *value);
int if_dom_token_list_supports(IllcaDomTokenList *list, const char *token, bool *out_supported);
int if_dom_token_list_toggle(IllcaDomTokenList *list, const char *token, int force, bool *out_present);
int if_dom_token_list_value(IllcaDomTokenList *list, IllcaBuf *out);
IllcaNode * if_dom_tree_walker_current(IllcaDomTreeWalker *walker);
void if_dom_tree_walker_destroy(IllcaDomTreeWalker *walker);
IllcaNode * if_dom_tree_walker_first_child(IllcaDomTreeWalker *walker);
IllcaNode * if_dom_tree_walker_last_child(IllcaDomTreeWalker *walker);
IllcaDomTreeWalker * if_dom_tree_walker_new(IllcaNode *root, uint32_t what_to_show, int (*filter)(void *ud, IllcaNode *node), void *filter_ud);
IllcaNode * if_dom_tree_walker_next_node(IllcaDomTreeWalker *walker);
IllcaNode * if_dom_tree_walker_next_sibling(IllcaDomTreeWalker *walker);
IllcaNode * if_dom_tree_walker_parent_node(IllcaDomTreeWalker *walker);
IllcaNode * if_dom_tree_walker_previous_node(IllcaDomTreeWalker *walker);
IllcaNode * if_dom_tree_walker_previous_sibling(IllcaDomTreeWalker *walker);
void if_dom_tree_walker_set_current(IllcaDomTreeWalker *walker, IllcaNode *node);
size_t if_dom_utf16_length(const char *text);
size_t if_dom_utf16_to_byte_offset(const char *text, size_t utf16_offset);
int if_dom_validate_qualified_name(int ns, const char *qualified, bool is_attr);
int if_dom_validation_message(IllcaNode *node, uint8_t *out, size_t cap);
bool if_dom_will_validate(IllcaNode *node);
void if_event_descriptor_list_free(IllcaEventDescriptorList *list);
int if_event_state_begin_dispatch(IllcaEventState *state);
bool if_event_state_end_dispatch(IllcaEventState *state);
void if_event_state_init(IllcaEventState *state, bool bubbles, bool cancelable, bool composed);
void if_event_state_prevent_default(IllcaEventState *state);
void if_event_state_set_cancel_bubble(IllcaEventState *state, bool value);
void if_event_state_set_return_value(IllcaEventState *state, bool value);
void if_event_state_stop_immediate(IllcaEventState *state);
void if_event_state_stop_propagation(IllcaEventState *state);
bool if_form_check_validity(IllcaNode *form, IllcaEventDescriptorList *out_events);
IllcaNode *if_form_default_button(IllcaNode *form);
int if_form_elements(IllcaNode *form, IllcaNodeList *out);
int if_form_encode_entries(const IllcaFormEntryList *entries, const char *enctype, const char *boundary, IllcaBuf *out, uint8_t *out_content_type, size_t content_type_cap);
int if_form_entry_list(IllcaNode *form, IllcaNode *submitter, IllcaFormEntryList *out);
void if_form_entry_list_free(IllcaFormEntryList *list);
int if_form_implicit_submission(IllcaNode *form, IllcaNode **out_submitter);
int if_form_invalid_controls(IllcaNode *form, IllcaNodeList *out);
bool if_form_report_validity(IllcaNode *form, IllcaEventDescriptorList *out_events, IllcaEventDescriptorList *out_focus_events);
int if_form_reset_plan(IllcaNode *form, IllcaEventDescriptorList *out_events);
int if_form_submit_plan(IllcaNode *form, IllcaNode *submitter, const char *base_url, bool interactive, IllcaFormSubmitPlan *out_plan, IllcaBuf *out_url, IllcaBuf *out_body, uint8_t *out_content_type, size_t content_type_cap, IllcaEventDescriptorList *out_events);
void if_mutation_observer_destroy(void *handle);
void if_mutation_observer_disconnect(void *handle);
void *if_mutation_observer_new(void);
int if_mutation_observer_observe(void *handle, IllcaDocument *doc, IllcaNode *target, const IllcaMutationOptions *options_in);
size_t if_mutation_observer_pending(void *handle);
int if_mutation_observer_set_callback(void *handle, IllcaMutationCallback callback, void *ud);
int if_mutation_observer_take_records(void *handle, IllcaMutationRecordList *out);
size_t if_mutation_observers_deliver(void);
size_t if_mutation_observers_pending(void);
void if_mutation_record_list_free(IllcaMutationRecordList *list);

/* http2.zig */
int if_h2_priority_update_encode(uint32_t stream_id, const uint8_t *priority, size_t priority_len, uint8_t *out, size_t cap, size_t *out_len);
int if_h2_priority_update_parse(const uint8_t *payload, size_t payload_len, uint32_t *stream_id_out, uint8_t *priority_out, size_t priority_cap, size_t *priority_len_out);

/* js.zig */
void if_js_set_ready_state(IllcaJsRuntime *rt_opaque, int state);

/* main.zig */
int if_host_devtools_dispatch(const char *message_json, uint8_t *buf, size_t cap);
int if_host_devtools_drain_events(uint8_t *buf, size_t cap);
void *if_host_ext_context(void);
int if_host_form_at(float page_x, float page_y, uint8_t *buf, size_t cap);
int if_host_form_set_value(const char *name_in, const char *value_in);
int if_host_form_submit(float page_x, float page_y, uint8_t *url_buf, size_t url_cap, uint8_t *method_buf, size_t method_cap, uint8_t *body_buf, size_t body_cap);
int if_host_link_rect_at(float page_x, float page_y, uint8_t *href_buf, size_t href_cap, float *rect4);
void if_host_set_ui_callback(int (*fn_ptr)(void *ud, const char *kind, const char *payload_json, char **out), void *ud);
bool if_host_take_pending_navigation(uint8_t *buf, size_t cap);
int if_host_video_control(int action, double value);
#ifndef IF_CSS_IMPORT_DEFINED
#define IF_CSS_IMPORT_DEFINED
typedef struct { char url[1024]; char layer[128]; char supports[512]; char media[512]; bool has_layer; bool layer_anonymous; } IllcaCssImport;
#endif
int if_css_parse_imports(const char *css, size_t len, IllcaCssImport *out, size_t cap, size_t *out_len);
int if_css_wrap_imported(const char *css_text, const char *layer, const char *supports, const char *media, char *out, size_t cap, size_t *out_len);
void if_host_set_animation_time(double seconds);
double if_host_animation_time(void);
float if_host_scroll_y(void);
int if_host_tick(double dt_s, float scroll_y);
int if_host_pointer(float page_x, float page_y, int buttons);
int if_host_focus_at(float page_x, float page_y, int focus_visible);
void if_host_clear_interaction(void);
void if_host_set_media_env(int dark, int reduced_motion, int hover_none, int pointer_coarse);
void if_host_set_target(const char *id);
int if_host_video_state(float *rect4, double *current_time, double *duration, int *playing, uint8_t *mime_buf, size_t mime_cap);
int if_host_video_take_segment(uint8_t *mime_buf, size_t mime_cap, uint8_t *buf, size_t cap, size_t *out_len, int *is_init, double *timestamp_offset);

/* memory.zig */

/* mobile.zig */
size_t if_mobile_accept_language(uint8_t *buf, size_t cap);
const char *if_mobile_locale(void);
int if_mobile_set_locale(const char *locale);

/* net.zig */
void if_http_alt_svc_clear(void);
bool if_http_alt_svc_lookup(const char *host, int port, uint8_t *alt_host_buf, size_t alt_host_cap, int *alt_port_out);
void if_http_alt_svc_observe(bool is_https, const char *host, int port, const char *header_value);
size_t if_http_cache_revalidating_count(void);
void if_http_clear_compression_dictionaries(void);
size_t if_http_compression_dictionary_count(void);
bool if_http_hsts_check(const char *host);
void if_http_hsts_clear(void);
size_t if_http_hsts_count(void);
void if_http_hsts_observe(bool is_https, const char *host, const char *header_value);
int if_http_register_compression_dictionary(const uint8_t *data, size_t len, uint8_t *hash_out);
int if_http_set_request_destination(const char *destination);
void if_http_store_cookie(const char *host, bool is_https, const char *request_path, const char *header_value);

/* pdf.zig */
int if_pdf_regenerate_appearances(IllcaPdf *doc_in, IllcaBuf *out_pdf);
int if_pdf_sign(IllcaPdf *doc_in, const char *field_name, const uint8_t *cert_der, size_t cert_len, const uint8_t *key_der, size_t key_len, const char *reason, const char *location, const char *name, const char *date_string, IllcaBuf *out_pdf);
int if_pdf_signatures_json(IllcaPdf *doc_in, IllcaBuf *out_json);
int if_pdf_signatures_verify_trust(IllcaPdf *doc_in, const uint8_t *anchors_pem, size_t anchors_len, int64_t now_unix, IllcaBuf *out_json, uint8_t *err, size_t errcap);

/* psl.zig */
bool if_psl_cookie_domain_allowed(const char *host_in, const char *domain_in, bool include_private);
bool if_psl_is_ip_host(const char *host_in);
bool if_psl_is_subdomain(const char *host_in, const char *domain_in);
size_t if_psl_public_suffix_label_count(const char *host_in, bool include_private);
bool if_psl_same_registrable_domain(const char *a_in, const char *b_in, bool include_private);

/* quic.zig */
int if_h3_client_request_trailers(IllcaH3Session *session_in, const IllcaNet2Header *headers, size_t count, const uint8_t *body, size_t body_len, const IllcaNet2Header *trailers, size_t trailer_count, uint64_t *out_stream_id);
int if_h3_request_udp_stream(const char *connect_host, uint16_t connect_port, const char *origin_host, uint16_t origin_port, const char *method, const char *path, const char *headers_text, const uint8_t *body, size_t body_len, const IllcaTlsOptions *opts, int timeout_ms, IllcaH3HeadersFn on_headers, IllcaH3DataFn on_data, void *ctx, int *out_status);
int if_h3_request_udp(const char *connect_host, uint16_t connect_port, const char *origin_host, uint16_t origin_port, const char *method, const char *path, const char *headers_text, const uint8_t *body, size_t body_len, const IllcaTlsOptions *opts, int timeout_ms, int *out_status, uint8_t **out_body, size_t *out_body_len, IllcaNet2OwnedHeader **out_headers, size_t *out_header_count);
int if_h3_server_next_request_trailers(IllcaH3Session *session_in, uint64_t *out_stream_id, IllcaNet2OwnedHeader **out_headers, size_t *out_count, uint8_t **out_body, size_t *out_body_len, IllcaNet2OwnedHeader **out_trailers, size_t *out_trailer_count);
int if_h3_server_respond_trailers(IllcaH3Session *session_in, uint64_t stream_id, const IllcaNet2Header *headers, size_t count, const uint8_t *body, size_t body_len, const IllcaNet2Header *trailers, size_t trailer_count);
int if_h3_stream_informational_headers(IllcaH3Session *session_in, uint64_t stream_id, IllcaNet2OwnedHeader **out_headers, size_t *out_count);
int if_h3_stream_result_trailers(IllcaH3Session *session_in, uint64_t stream_id, IllcaNet2OwnedHeader **out_headers, size_t *out_count, uint8_t **out_body, size_t *out_body_len, IllcaNet2OwnedHeader **out_trailers, size_t *out_trailer_count);
int if_h3_stream_trailers(IllcaH3Session *session_in, uint64_t stream_id, IllcaNet2OwnedHeader **out_trailers, size_t *out_count);
size_t if_quic_conn_active_local_cid_count(const IllcaQuicConn *conn);
size_t if_quic_conn_active_peer_cid_count(const IllcaQuicConn *conn);
uint64_t if_quic_conn_early_bytes_received(const IllcaQuicConn *conn);
uint64_t if_quic_conn_early_bytes_sent(const IllcaQuicConn *conn);
int if_quic_conn_early_data_accepted(const IllcaQuicConn *conn);
int if_quic_conn_early_data_state(const IllcaQuicConn *conn);
int if_quic_conn_ech_state(const IllcaQuicConn *conn);
int if_quic_conn_feed_from(IllcaQuicConn *conn_in, const uint8_t *data, size_t len, uint64_t now_us_in, const uint8_t *addr, size_t addr_len);
int if_quic_conn_issue_connection_id(IllcaQuicConn *conn_in);
int if_quic_conn_migrate(IllcaQuicConn *conn_in);
int if_quic_conn_migrate_to(IllcaQuicConn *conn_in, const uint8_t *addr, size_t addr_len);
int if_quic_conn_migrate_to_preferred(IllcaQuicConn *conn_in);
int if_quic_conn_migration_state(const IllcaQuicConn *conn);
bool if_quic_conn_path_validated(const IllcaQuicConn *conn);
int if_quic_conn_poll_to(IllcaQuicConn *conn_in, uint8_t *out, size_t cap, size_t *out_len, uint64_t now_us_in, uint8_t *addr_out, size_t addr_cap, size_t *addr_len_out);
int if_quic_conn_preferred_address(const IllcaQuicConn *conn, uint8_t *ipv4_out, uint16_t *ipv4_port_out, uint8_t *ipv6_out, uint16_t *ipv6_port_out);
bool if_quic_conn_resumed(const IllcaQuicConn *conn);
int if_quic_conn_retire_peer_connection_id(IllcaQuicConn *conn_in, uint64_t sequence);
int if_quic_conn_rotate_connection_id(IllcaQuicConn *conn_in, uint64_t retire_prior_to);
IllcaQuicConn * if_quic_conn_server_new_ech(const uint8_t *cert_der, size_t cert_len, const uint8_t *priv, const char *alpn, uint32_t flags, const uint8_t *ech_config_list, size_t ech_config_list_len, const uint8_t *ech_priv, const uint8_t *retry_configs, size_t retry_configs_len);
int if_quic_conn_server_set_preferred_address(IllcaQuicConn *conn_in, const uint8_t *ipv4, uint16_t ipv4_port, const uint8_t *ipv6, uint16_t ipv6_port);
int if_quic_conn_set_disable_active_migration(IllcaQuicConn *conn_in, bool disabled);
bool if_quic_conn_stateless_reset_received(const IllcaQuicConn *conn);
void if_quic_sender_reset_path(IllcaQuicSender *sender);
int if_quic_stateless_reset(const uint8_t *token, uint8_t *out, size_t cap, size_t *out_len);
int if_quic_version_negotiation_encode(const uint8_t *dcid, size_t dcid_len, const uint8_t *scid, size_t scid_len, uint8_t *out, size_t cap, size_t *out_len);

/* regex_jit.zig */
int if_regex_group_index(const void *re_in, const char *name);
const char *if_regex_group_name(const void *re_in, size_t group);
bool if_regex_has_complex(const void *re_in);

/* render.zig */
float if_text_width_css(const char *families_css, int weight, int style, float stretch_percent, const char *text, float font_size, float letter_spacing, float word_spacing, int flags);

/* security.zig */
bool if_devtools_check_breakpoint(void *dt_in, const char *url, int line, int column);
int if_devtools_drain_input(void *dt_in, IllcaBuf *out);
bool if_devtools_is_paused(const void *dt_in);
int if_devtools_notify_exception(void *dt_in, const char *description, const char *url, int line, int column);
int if_devtools_notify_frame_navigated(void *dt_in, const char *url);
int if_devtools_notify_lifecycle(void *dt_in, const char *name);
int if_devtools_notify_log(void *dt_in, const char *source, const char *level, const char *text, const char *url);
int if_devtools_notify_network_finished(void *dt_in, const char *request_id, int64_t encoded_bytes, bool failed, const char *error_text);
int if_devtools_notify_network_request(void *dt_in, const char *request_id, const char *url, const char *method);
int if_devtools_notify_script_parsed(void *dt_in, const char *url, const char *source);
int if_devtools_set_event_sink(void *dt_in, void (*sink)(void *arg0, const char *arg1), void *ud);
int if_devtools_set_host(void *dt_in, const IllcaDevToolsHost *host);
int if_devtools_set_host2(void *dt_in, const IllcaDevToolsHost2 *host);
int if_devtools_set_network_body(void *dt_in, const char *request_id, const char *body, bool base64_encoded);
int if_devtools_set_storage(void *dt_in, const char *storage_json);
int if_devtools_state_json(void *dt_in, IllcaBuf *out);
int if_sandbox_apply(int kind);
int if_sandbox_apply_with_profile_dir(int kind, const char *profile_dir);
int if_sandbox_landlock_profile_dir(int dir_fd);
int if_sandbox_landlock_readonly_dir(int dir_fd);
int if_sandbox_seatbelt_profile(int kind, IllcaBuf *out);
int if_sandbox_unshare_namespaces(int kind);
uint64_t if_sandbox_windows_mitigations(int kind);
void if_trust_anchors_cache_clear(void);
bool if_trust_cert_pin_check(const uint8_t *chain_pem, size_t chain_len, const char *pins);
int if_trust_cert_pin_sha256(const uint8_t *chain_pem, size_t chain_len, IllcaBuf *out);
int if_trust_verify_system_der(const uint8_t *chain_der, size_t chain_len, const char *hostname, int64_t now_unix, uint8_t *err, size_t errcap);

/* text.zig */
int if_text_east_asian_width(uint32_t codepoint);
int if_text_first_letter_range(const uint8_t *text, size_t len, size_t *out_start, size_t *out_end);
int if_text_first_line_range(const uint8_t *text, size_t len, float max_width, float char_width, size_t *out_end);
int if_text_hyphenation_points(const uint8_t *text, size_t len, size_t *out_offsets, size_t cap, size_t *out_count);
int if_text_justify_plan(const uint8_t *text, size_t len, float natural_width, float target_width, int mode, IllcaJustifyPlan *out);
int if_text_ruby_plan(float base_width, float ruby_width, uint32_t ruby_cluster_count, int align_mode, bool allow_overhang, IllcaRubyPlan *out);
int if_text_sentence_starts(const uint8_t *text, size_t len, size_t *out_starts, size_t cap, size_t *out_count);
int if_text_shape_vertical(const IllcaFontChain *chain, const uint8_t *text, size_t len, float size, IllcaVerticalGlyph *out, size_t cap, size_t *out_count, float *out_height);
int if_text_tcy_runs(const uint8_t *text, size_t len, uint32_t max_run, size_t *out_starts, size_t *out_ends, size_t cap, size_t *out_count);
int if_text_vertical_orientation(uint32_t codepoint);

/* tls.zig */
bool if_tls_grease_ech_enabled(void);
void if_tls_set_grease_ech_enabled(bool enabled);

/* tor.zig */
int if_tor_verify_consensus_text(const uint8_t *text, size_t text_len, const uint8_t *keys_text, size_t keys_len, const char *pinned_csv, size_t *out_valid, size_t *out_total);

/* video.zig */
int if_h264_decode_slice_refs(const uint8_t *nal, size_t len, const IllcaH264Sps *sps, const IllcaH264Pps *pps, const IllcaH264Frame *const *refs_l0, size_t num_l0, const IllcaH264Frame *const *refs_l1, size_t num_l1, const int32_t *ref_poc_l0, const int32_t *ref_poc_l1, int cur_poc, IllcaH264Frame *out, uint8_t *err, size_t errcap);

/* vpx.zig */
int if_vp9_decode_frame(IllcaVp9Decoder *decoder, const uint8_t *data, size_t len, uint8_t *y, uint8_t *u, uint8_t *v, size_t y_stride, size_t uv_stride, IllcaVp8DecodeInfo *info);
IllcaVp9Decoder * if_vp9_decoder_create();
void if_vp9_decoder_destroy(IllcaVp9Decoder *decoder);

/* wasm.zig */
int if_wasm_instance_exception_arg(const AmWasmInstance *inst, size_t i, AmWasmValue *out);
size_t if_wasm_instance_exception_arg_count(const AmWasmInstance *inst);
void if_wasm_instance_exception_clear(AmWasmInstance *inst);
int if_wasm_instance_exception_tag(const AmWasmInstance *inst);
uint64_t if_wasm_instance_exception_tag_id(const AmWasmInstance *inst);
uint64_t if_wasm_instance_tag_id(const AmWasmInstance *inst, uint32_t tag_index);
size_t if_wasm_module_tag_count(const AmWasmModule *m);

/* webgl.zig */
void if_gl_bind_vertex_array(AmGl *gl, unsigned int vao);
void if_gl_blend_color(AmGl *gl, float r, float gg, float b, float a);
void if_gl_delete_vertex_array(AmGl *gl, unsigned int vao);
int if_gl_draw_arrays_instanced(AmGl *gl, int mode, int first, int count, int instance_count);
int if_gl_draw_elements_instanced(AmGl *gl, int mode, int count, int itype, size_t offset, int instance_count);
int if_gl_draw_range_elements(AmGl *gl, int mode, unsigned int start, unsigned int end, int count, int itype, size_t offset);
unsigned int if_gl_gen_vertex_array(AmGl *gl);
bool if_gl_is_vertex_array(const AmGl *gl, unsigned int vao);
void if_gl_vertex_attrib_divisor(AmGl *gl, unsigned int index, unsigned int divisor);
void if_gl_vertex_attrib_i_pointer(AmGl *gl, unsigned int index, int size, int atype, int stride, size_t offset);
int if_gpu_begin_render_pass_ex(AmGpuDevice *dev, unsigned int texture, unsigned int resolve_texture, unsigned int depth_texture, float r, float g, float b, float a, float depth_clear, int stencil_clear, int load_op);
int if_gpu_bundle_command_count(AmGpuDevice *dev, unsigned int bundle);
int if_gpu_bundle_draw(AmGpuDevice *dev, unsigned int bundle, int vertex_count, int first_vertex);
int if_gpu_bundle_draw_indexed(AmGpuDevice *dev, unsigned int bundle, int index_count, int first_index, int base_vertex);
int if_gpu_bundle_draw_indexed_indirect(AmGpuDevice *dev, unsigned int bundle, unsigned int buffer, size_t offset);
int if_gpu_bundle_draw_indexed_instanced(AmGpuDevice *dev, unsigned int bundle, int index_count, int instance_count, int first_index, int base_vertex, int first_instance);
int if_gpu_bundle_draw_indirect(AmGpuDevice *dev, unsigned int bundle, unsigned int buffer, size_t offset);
int if_gpu_bundle_draw_instanced(AmGpuDevice *dev, unsigned int bundle, int vertex_count, int instance_count, int first_vertex, int first_instance);
int if_gpu_bundle_set_bind_group(AmGpuDevice *dev, unsigned int bundle, unsigned int group);
int if_gpu_bundle_set_index_buffer(AmGpuDevice *dev, unsigned int bundle, unsigned int buffer, size_t offset, int format);
int if_gpu_bundle_set_pipeline(AmGpuDevice *dev, unsigned int bundle, unsigned int pipeline);
int if_gpu_bundle_set_vertex_buffer(AmGpuDevice *dev, unsigned int bundle, int slot, unsigned int buffer, size_t offset);
int if_gpu_copy_buffer_to_texture_ex(AmGpuDevice *dev, unsigned int buffer, size_t offset, size_t bytes_per_row, unsigned int texture, int dst_x, int dst_y, int width, int height);
int if_gpu_copy_texture_to_buffer_ex(AmGpuDevice *dev, unsigned int texture, int src_x, int src_y, int width, int height, unsigned int buffer, size_t offset, size_t bytes_per_row);
int if_gpu_copy_texture_to_texture_ex(AmGpuDevice *dev, unsigned int src_id, int src_x, int src_y, unsigned int dst_id, int dst_x, int dst_y, int width, int height);
unsigned int if_gpu_create_render_bundle_encoder(AmGpuDevice *dev);
unsigned int if_gpu_create_sampler_ex(AmGpuDevice *dev, int mag, int min, int mipmap, int wrap_u, int wrap_v, float lod_min, float lod_max, int max_anisotropy);
unsigned int if_gpu_create_texture_ex(AmGpuDevice *dev, int width, int height, int format, int usage, int mip_levels, int sample_count);
void if_gpu_destroy_render_bundle(AmGpuDevice *dev, unsigned int bundle);
int if_gpu_dispatch_indirect(AmGpuDevice *dev, unsigned int buffer, size_t offset);
int if_gpu_draw_indexed_indirect(AmGpuDevice *dev, unsigned int buffer, size_t offset);
int if_gpu_draw_indexed_instanced(AmGpuDevice *dev, int index_count, int instance_count, int first_index, int base_vertex, int first_instance);
int if_gpu_draw_indirect(AmGpuDevice *dev, unsigned int buffer, size_t offset);
int if_gpu_draw_instanced(AmGpuDevice *dev, int vertex_count, int instance_count, int first_vertex, int first_instance);
int if_gpu_execute_bundle(AmGpuDevice *dev, unsigned int bundle);
int if_gpu_finish_render_bundle(AmGpuDevice *dev, unsigned int bundle);
int if_gpu_generate_mipmaps(AmGpuDevice *dev, unsigned int texture);
int if_gpu_pipeline_add_attribute_slot(AmGpuDevice *dev, unsigned int pipeline, int location, size_t offset, int format, int slot);
void if_gpu_pipeline_set_alpha_to_coverage(AmGpuDevice *dev, unsigned int pipeline, bool enabled);
void if_gpu_pipeline_set_blend_state(AmGpuDevice *dev, unsigned int pipeline, bool enabled, int src, int dst, int op, int src_a, int dst_a, int op_a);
int if_gpu_pipeline_set_buffer_layout(AmGpuDevice *dev, unsigned int pipeline, int slot, size_t stride, bool instance_step);
void if_gpu_pipeline_set_color_mask(AmGpuDevice *dev, unsigned int pipeline, int mask);
void if_gpu_pipeline_set_depth_bias(AmGpuDevice *dev, unsigned int pipeline, float bias);
int if_gpu_pipeline_set_multisample(AmGpuDevice *dev, unsigned int pipeline, int sample_count, bool alpha_to_coverage);
int if_gpu_read_texture_mip(AmGpuDevice *dev, unsigned int texture, int level, uint8_t *out, size_t bytes_per_row);
int if_gpu_resolve_texture(AmGpuDevice *dev, unsigned int src_id, unsigned int dst_id);
void if_gpu_set_resolve_target(AmGpuDevice *dev, unsigned int texture);
int if_gpu_texture_mip_levels(AmGpuDevice *dev, unsigned int texture);
uint32_t * if_gpu_texture_mip_pixels(AmGpuDevice *dev, unsigned int texture, int level);
int if_gpu_texture_mip_size(AmGpuDevice *dev, unsigned int texture, int level, int *out_w, int *out_h);
int if_gpu_texture_sample_count(AmGpuDevice *dev, unsigned int texture);
int if_gpu_write_texture_mip(AmGpuDevice *dev, unsigned int texture, int level, int x, int y, int width, int height, const uint8_t *data, size_t bytes_per_row);

/* audio.zig */

/* extdeep.zig */
int if_ext_cose_key_verify(const uint8_t *cose, size_t cose_len, const uint8_t *cose_key, size_t cose_key_len, IllcaBuf *out_json);
int if_ext_cose_verify(const uint8_t *cose, size_t cose_len, const uint8_t *spki_der, size_t spki_len, IllcaBuf *out_json);
int if_ext_crx_verify(const char *path, IllcaBuf *out_json);
int if_ext_package_cose_verify(const char *path, const uint8_t *anchors_pem, size_t anchors_len, int64_t now_unix, IllcaBuf *out_json, uint8_t *err, size_t errcap);
int if_ext_package_signer_info(const char *path, IllcaBuf *out_json);
bool if_ext_web_accessible_for(const char *ext_dir, const char *resource_path, const char *page_url, const char *caller_extension_id);

/* font.zig */
uint32_t if_font_glyph_id_variation(const IllcaFont *font, uint32_t codepoint, uint32_t variation_selector);

/* main.zig */
bool if_host_take_pending_post(uint8_t *url_buf, size_t url_cap, uint8_t *body_buf, size_t body_cap);

/* schemes.zig */
int if_download_filename_from_disposition(const char *header, IllcaBuf *out);
int if_download_stream_begin(int id, int64_t total_bytes, const char *content_disposition, const char *etag);
int if_download_stream_chunk(int id, const uint8_t *data, size_t len);
int if_download_stream_finish(int id, bool ok, const char *err_text);

/* tor.zig */
int if_tor_guard_export(IllcaBuf *out);
int if_tor_guard_import(const uint8_t *text, size_t len);
int if_tor_guard_info(IllcaBuf *out_json);
int if_tor_guard_load(const char *path);
int if_tor_guard_save(const char *path);
int if_tor_set_guard_state_path(const char *path);
void if_tor_set_tls_peer_cert_provider(int (*provider)(void *ctx, IllcaTlsConn *conn, IllcaBuf *out_der), void *ctx);
int if_tor_tls_bind_status(void);
int if_tor_certs_fail_stage(void);
int if_tor_parse_versions_cell(const uint8_t *data, size_t len, int *out_negotiated, size_t *out_consumed);
int if_tor_parse_cell(const uint8_t *data, size_t len, uint32_t *out_circ_id, int *out_cmd, size_t *out_payload_offset, size_t *out_payload_len, size_t *out_consumed);
int if_tor_parse_netinfo(const uint8_t *payload, size_t len, uint32_t *out_timestamp, int *out_other_type, size_t *out_other_len, int *out_my_count);
int if_tor_parse_auth_challenge(const uint8_t *payload, size_t len, int *out_methods, size_t cap, size_t *out_method_count);
int if_tor_verify_certs_cell(const uint8_t *payload, size_t payload_len, const uint8_t *identity_ed25519, const uint8_t *tls_cert_der, size_t tls_cert_len, bool *out_tls_bound);
int if_tor_verify_certs_cell_rsa(const uint8_t *payload, size_t payload_len, const uint8_t *identity_ed25519, const uint8_t *identity_rsa_sha1, const uint8_t *tls_cert_der, size_t tls_cert_len, bool *out_tls_bound);
int if_tor_verify_consensus_text_at(const uint8_t *text, size_t text_len, const uint8_t *keys_text, size_t keys_len, const char *pinned_csv, int64_t now_unix, size_t *out_valid, size_t *out_total);
int if_tor_verify_descriptor_signature(const uint8_t *text, size_t text_len, const uint8_t *signing_key);

/* wasm.zig */
size_t if_wasm_instance_gc_collect(AmWasmInstance *inst);
void if_wasm_instance_gc_set_limits(AmWasmInstance *inst, size_t threshold, size_t hard_cap);
int if_wasm_instance_gc_stats(const AmWasmInstance *inst, AmWasmGcStats *out);

/* webapi.zig */

/* webapi.zig */

/* main.zig */
int if_host_drm_set_issuers(const IllcaDrmIssuerKey *issuers, size_t issuer_count, uint32_t min_key_epoch);
int if_host_drm_attach_core(void *core);
int if_host_drm_attach_eme(void *eme);
size_t if_host_drm_issuer_count(void);
int if_host_devtools_state_json(uint8_t *buf, size_t cap);
int if_host_sandbox_apply(int kind, const char *profile_dir);
void if_host_cancel(void);
int if_host_take_pending_navigation2(uint8_t *buf, size_t cap, int *out_kind);
int if_host_navigate_post(const char *url, const char *body, const char *content_type);
int if_host_anchor_y(const char *fragment, float *out_y);
int if_host_find(const char *query, int direction, float *rect4, int *out_index, int *out_count);
int if_host_text_at(float page_x, float page_y, uint8_t *buf, size_t cap, float *rect4);

const char *if_opt_arch_name(int arch);
bool if_regex_jit_native(const void *re_in);

/* html.zig */
bool if_dom_tree_walker_detached(IllcaDomTreeWalker *walker);
IllcaNode * if_dom_tree_walker_root(IllcaDomTreeWalker *walker);
bool if_dom_node_iterator_detached(IllcaDomNodeIterator *iter);
bool if_dom_range_detached(IllcaDomRange *range);
void if_dom_selection_destroy(IllcaDomSelection *sel);
bool if_dom_selection_detached(IllcaDomSelection *sel);
void if_dom_layout_set_provider(IllcaDomLayoutNodeFn node_fn, IllcaDomLayoutRangeFn range_fn, void *ud);
int if_dom_layout_set_provider_for_doc(IllcaDocument *doc, IllcaDomLayoutNodeFn node_fn, IllcaDomLayoutRangeFn range_fn, void *ud);
bool if_dom_layout_provider_registered(IllcaDocument *doc);
int if_dom_element_layout_metrics(IllcaNode *node, IllcaDomLayoutMetrics *out);
int if_dom_element_bounding_rect(IllcaNode *node, IllcaDomRect *out);
int if_dom_element_client_rects(IllcaNode *node, IllcaDomRect *out_rects, size_t cap, size_t *out_len);
IllcaNode *if_dom_element_offset_parent(IllcaNode *node);
double if_dom_element_offset_left(IllcaNode *node);
double if_dom_element_offset_top(IllcaNode *node);
double if_dom_element_offset_width(IllcaNode *node);
double if_dom_element_offset_height(IllcaNode *node);
double if_dom_element_client_left(IllcaNode *node);
double if_dom_element_client_top(IllcaNode *node);
double if_dom_element_client_width(IllcaNode *node);
double if_dom_element_client_height(IllcaNode *node);
double if_dom_element_scroll_left(IllcaNode *node);
double if_dom_element_scroll_top(IllcaNode *node);
double if_dom_element_scroll_width(IllcaNode *node);
double if_dom_element_scroll_height(IllcaNode *node);
int if_dom_range_client_rects(IllcaDomRange *range, IllcaDomRect *out_rects, size_t cap, size_t *out_len);
int if_dom_range_bounding_rect(IllcaDomRange *range, IllcaDomRect *out);

/* security.zig */
bool if_coep_allows(const char *coep, const char *corp, const char *resource_url, const char *page_url, bool cors_mode);
bool if_coop_allows(const char *coop, const char *opener_url, const char *page_url);

/* webapi.zig */
int if_wa_mse_change_type(IllcaWaMseSourceBuffer *buffer_in, const char *mime_type);
int if_wa_mse_buffered_text(const IllcaWaMseSourceBuffer *buffer_in, char **out);

/* base.zig */
const char *if_buf_cstr_ex(IllcaBuf *b, IllcaMem *mem, int category, uint32_t tab, uint32_t origin);

/* css_transform.zig */
uint32_t if_color_from_oklab(float l, float a, float b, float alpha);
bool if_color_to_oklab(uint32_t color, float *out);

/* crypto.zig */
int if_mlkem768_decaps(const uint8_t *dk, const uint8_t *ct, uint8_t *ss);
int if_mlkem768_encaps(const uint8_t *ek, uint8_t *ct, uint8_t *ss);
int if_mlkem768_encaps_internal(const uint8_t *ek, const uint8_t *m, uint8_t *ct, uint8_t *ss);
int if_mlkem768_keygen(uint8_t *ek, uint8_t *dk);
int if_mlkem768_keygen_internal(const uint8_t *d, const uint8_t *z, uint8_t *ek, uint8_t *dk);
int if_sha3_256(const uint8_t *data, size_t len, uint8_t *out);
int if_sha3_512(const uint8_t *data, size_t len, uint8_t *out);
int if_shake128(const uint8_t *data, size_t len, uint8_t *out, size_t out_len);
int if_shake256(const uint8_t *data, size_t len, uint8_t *out, size_t out_len);

/* js.zig */
size_t if_js_gc_relieve(IllcaJsRuntime *rt_opaque, int stage);
void if_js_set_devtools(IllcaJsRuntime *rt_opaque, void *devtools);
int if_js_set_memory(IllcaJsRuntime *rt_opaque, void *mem, uint32_t tab, uint32_t origin);
void if_js_set_script_url(IllcaJsRuntime *rt_opaque, const char *url);

/* layout.zig */
bool if_layout_node_baseline(const IllcaNode *node, float *out_first, float *out_last);
int if_layout_register_dom_provider(IllcaDocument *doc);

/* net.zig */
void if_http_clear_cookie_context(void);
void if_http_set_cookie_context(const char *top_host, bool top_https, bool is_top_level);
void if_http_store_cookie_ctx(const char *host, bool is_https, const char *request_path, const char *header_value, const char *top_host);
bool if_http_alt_svc_should_try(bool is_https, bool has_proxy, const char *method, size_t body_len);
int if_http_cookie_header(const char *host, const char *path, bool is_https, const char *top_host, bool top_https, bool is_top_level, const char *method, uint8_t *out, size_t out_cap);

/* render.zig */
void if_rasterize_scaled(const IllcaDisplayList *dl, IllcaFramebuffer *fb, float scroll_y, float scale);
float if_render_set_scale(float scale);
float if_render_scale(void);
int if_render_register_webfont(const uint8_t *data, size_t len, int face_index);
int if_render_register_webfont_ex(const uint8_t *data, size_t len, int face_index, const IllcaFaceDescriptor *desc);
int if_render_register_webfont_local(const char *local_name, const IllcaFaceDescriptor *desc);
size_t if_render_webfont_count(void);
void if_render_clear_webfonts(void);
int if_render_webfont_display_state(int font_display, int elapsed_ms, bool loaded);
void if_render_memory_warning(void);
size_t if_render_set_font_cache_budget(size_t bytes);
int if_render_set_font_file(int role, const char *path);
int if_render_set_font_data(int role, const uint8_t *data, size_t len, int face_index);
typedef struct IllcaFont IllcaFont;
typedef struct IllcaFontData IllcaFontData;
int if_font_data_create(const uint8_t *data, size_t len, IllcaFontData **out);
void if_font_data_destroy(IllcaFontData *blob);
int if_font_load_shared(IllcaFontData *blob, int face_index, IllcaFont **out);
size_t if_font_data_ref_count(const IllcaFont *font);
int if_render_font_role_family(int role, uint8_t *buf, size_t cap);
int if_render_font_role_has_glyph(int role, uint32_t codepoint);
void if_render_font_cache_clear(void);
void if_render_font_cache_stats(size_t *out_bytes, size_t *out_entries, size_t *out_budget);
int if_render_destination_gamut(void);
uint32_t if_render_gamut_map(uint32_t color, int src_kind, int dst_kind);
void if_render_set_destination_gamut(int kind);

/* security.zig */
bool if_trust_spki_pin_check(const uint8_t *chain_pem, size_t chain_len, const char *pins);
int if_trust_spki_pin_sha256(const uint8_t *chain_pem, size_t chain_len, IllcaBuf *out);

int if_document_lifecycle_advance(IllcaDocument *doc, int stage, IllcaEventDescriptorList *out_events);
int if_document_ready_state(const IllcaDocument *doc, IllcaBuf *out);
int if_document_ready_state_code(const IllcaDocument *doc);
int if_dom_input_display_name(IllcaNode *node, IllcaBuf *out, bool *found);
int if_dom_input_set_value_from_path(IllcaDocument *doc, IllcaNode *node, const char *path);
int if_dom_named_access(IllcaDocument *doc, const char *name, IllcaNodeList *out);
const uint8_t *if_form_pending_body_data(size_t *out_len);
void if_form_pending_clear(void);
const char *if_form_pending_content_type(void);
int if_form_pending_take(IllcaBuf *out_body, uint8_t *out_content_type, size_t content_type_cap);
int if_form_prepare_submit(IllcaNode *form, IllcaNode *submitter, const char *base_url, IllcaBuf *out_url, uint8_t *out_method, size_t method_cap, uint8_t *out_content_type, size_t content_type_cap, size_t *out_body_len);

void *if_host_mem(void);

#ifdef __cplusplus
}
#endif

#endif
