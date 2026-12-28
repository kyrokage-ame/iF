#ifndef IF_MEDIA_H
#define IF_MEDIA_H
#include "illca.h"
#ifdef __cplusplus
extern "C" {
#endif
typedef struct { float *samples; size_t frames; int channels; int sample_rate; } IllcaPcm;
void if_pcm_free(IllcaPcm *pcm);
int if_wav_decode(const uint8_t *data, size_t len, IllcaPcm *out, char *err, size_t errcap);
int if_wav_encode(const IllcaPcm *pcm, int bits, uint8_t **out, size_t *out_len);
int if_audio_resample(const IllcaPcm *in, int out_rate, int quality, IllcaPcm *out);
int if_audio_apply_volume_pan(IllcaPcm *pcm, float volume, float pan);
int if_audio_mix(IllcaPcm *dst, const IllcaPcm *src, size_t dst_frame, float volume, float pan);
int if_audio_convert_channels(const IllcaPcm *in, int out_channels, IllcaPcm *out);
typedef struct { int sample_rate; int channels; int bitrate_kbps; int frame_bytes; int samples_per_frame; int mpeg_version; int layer; int mode; int mode_extension; bool padding; bool crc_present; } IllcaMp3Info;
typedef struct IllcaMp3 IllcaMp3;
IllcaMp3 *if_mp3_new(void);
void if_mp3_free(IllcaMp3 *dec);
void if_mp3_reset(IllcaMp3 *dec);
int if_mp3_parse_header(const uint8_t *data, size_t len, IllcaMp3Info *info);
int if_mp3_decode_frame(IllcaMp3 *dec, const uint8_t *data, size_t len, IllcaPcm *out, int *consumed, IllcaMp3Info *info);
int if_mp3_decode_all(const uint8_t *data, size_t len, IllcaPcm *out, IllcaMp3Info *info, char *err, size_t errcap);
typedef struct { int sample_rate; int channels; int bits_per_sample; uint64_t total_samples; int min_blocksize; int max_blocksize; int frames_decoded; } IllcaFlacInfo;
int if_flac_decode(const uint8_t *data, size_t len, IllcaPcm *out, IllcaFlacInfo *info, char *err, size_t errcap);
typedef struct { size_t pages; size_t packets; uint32_t serial; int64_t last_granule; size_t crc_errors; size_t bytes; bool bos_seen; bool eos_seen; } IllcaOggInfo;
int if_ogg_parse(const uint8_t *data, size_t len, IllcaOggInfo *info);
int if_ogg_packet(const uint8_t *data, size_t len, size_t index, uint8_t **out, size_t *out_len, int64_t *granule);
typedef struct { int channels; int sample_rate; int bitrate_max; int bitrate_nominal; int bitrate_min; int blocksize0; int blocksize1; size_t codebooks; size_t floors; size_t residues; size_t mappings; size_t modes; size_t comments; char vendor[128]; } IllcaVorbisInfo;
int if_vorbis_parse_ogg(const uint8_t *data, size_t len, IllcaVorbisInfo *info, char *err, size_t errcap);
int if_vorbis_packet_mode(const uint8_t *data, size_t len, const IllcaVorbisInfo *info, int *mode, int *blocksize);
typedef struct { char major_brand[8]; uint32_t minor_version; uint64_t duration_ms; uint32_t timescale; size_t box_count; size_t track_count; bool has_moov; bool has_mdat; bool has_mvhd; } IllcaMp4Info;
typedef struct { int track_id; int handler; char codec[8]; int width; int height; uint32_t timescale; uint64_t duration; size_t sample_count; uint64_t sample_bytes; uint64_t first_sample_offset; uint32_t first_sample_size; int channels; int sample_rate; bool has_avcc; bool has_hvcc; bool has_esds; } IllcaMp4Track;
int if_mp4_parse(const uint8_t *data, size_t len, IllcaMp4Info *info, IllcaMp4Track *tracks, size_t track_cap);
int if_mp4_sample(const uint8_t *data, size_t len, size_t track_index, size_t sample_index, const uint8_t **out, size_t *out_len, uint64_t *pts);
typedef struct { char doc_type[16]; int doc_version; uint64_t duration_ms; size_t track_count; size_t cluster_count; size_t block_count; size_t simple_block_count; bool has_seek_head; bool has_cues; } IllcaWebmInfo;
typedef struct { uint64_t number; int type; char codec[32]; int width; int height; int channels; int sample_rate; uint64_t default_duration_ns; size_t codec_private_len; } IllcaWebmTrack;
int if_webm_parse(const uint8_t *data, size_t len, IllcaWebmInfo *info, IllcaWebmTrack *tracks, size_t track_cap);
int if_webm_block(const uint8_t *data, size_t len, size_t block_index, uint64_t *track, int64_t *timecode, const uint8_t **out, size_t *out_len, bool *keyframe);
typedef struct { int profile_idc; int level_idc; int sps_id; int chroma_format_idc; int bit_depth_luma; int width; int height; int width_mbs; int height_mbs; int log2_max_frame_num; int pic_order_cnt_type; int log2_max_pic_order_cnt; int max_num_ref_frames; bool frame_mbs_only; bool direct_8x8_inference; bool vui_present; int fps_num; int fps_den; } IllcaH264Sps;
typedef struct { int pps_id; int sps_id; bool entropy_coding_mode; bool bottom_field_pic_order_present; int num_slice_groups; int num_ref_idx_l0; int num_ref_idx_l1; bool weighted_pred; int weighted_bipred; int pic_init_qp; int chroma_qp_index_offset; bool deblocking_filter_control_present; bool constrained_intra_pred; bool redundant_pic_cnt_present; bool transform_8x8_mode; } IllcaH264Pps;
typedef struct { int first_mb; int slice_type; int pps_id; int frame_num; int idr_pic_id; int pic_order_cnt_lsb; int slice_qp_delta; int qp; bool is_idr; size_t header_bits; } IllcaH264Slice;
int if_h264_next_nal(const uint8_t *data, size_t len, size_t offset, int length_size, int *nal_type, int *nal_ref_idc, size_t *nal_offset, size_t *nal_len, size_t *next_offset);
int if_h264_parse_sps(const uint8_t *nal, size_t len, IllcaH264Sps *sps);
int if_h264_parse_pps(const uint8_t *nal, size_t len, IllcaH264Pps *pps);
int if_h264_parse_slice_header(const uint8_t *nal, size_t len, const IllcaH264Sps *sps, const IllcaH264Pps *pps, IllcaH264Slice *slice);
typedef struct { int width; int height; uint8_t *y; uint8_t *u; uint8_t *v; size_t mb_count; size_t nonzero_coeffs; size_t i4x4_mbs; size_t i16x16_mbs; size_t ipcm_mbs; } IllcaH264Frame;
void if_h264_frame_free(IllcaH264Frame *frame);
int if_h264_decode_i_slice(const uint8_t *nal, size_t len, const IllcaH264Sps *sps, const IllcaH264Pps *pps, IllcaH264Frame *out, char *err, size_t errcap);
int if_video_first_frame_rgba(const uint8_t *data, size_t len, uint8_t **out_rgba, int *out_w, int *out_h, char *err, size_t errcap);
void if_video_frame_rgba_free(uint8_t *rgba);
typedef struct { int width; int height; double duration_s; int codec; bool has_audio; } IllcaVideoProbe;
int if_video_probe(const uint8_t *data, size_t len, IllcaVideoProbe *out);
int if_video_frame_rgba_at(const uint8_t *data, size_t len, double time_s, uint8_t **out_rgba, int *out_w, int *out_h, double *out_time, char *err, size_t errcap);
typedef struct IllcaVideoPlayer IllcaVideoPlayer;
IllcaVideoPlayer *if_video_player_open(const uint8_t *data, size_t len, IllcaVideoProbe *out_probe, char *err, size_t errcap);
void if_video_player_close(IllcaVideoPlayer *player);
int if_video_player_next(IllcaVideoPlayer *player, uint8_t **out_rgba, int *out_w, int *out_h, double *out_ts, double *out_dur, char *err, size_t errcap);
int if_video_player_seek(IllcaVideoPlayer *player, double time_s, char *err, size_t errcap);
int if_video_player_append(IllcaVideoPlayer *player, const uint8_t *data, size_t len, char *err, size_t errcap);
int if_video_player_append_audio(IllcaVideoPlayer *player, const uint8_t *data, size_t len, char *err, size_t errcap);
int if_video_player_set_stream_open(IllcaVideoPlayer *player, bool open);
int if_video_player_audio(IllcaVideoPlayer *player, IllcaPcm *out, char *err, size_t errcap);
int if_video_player_audio_slice(IllcaVideoPlayer *player, double start_s, double duration_s, IllcaPcm *out, char *err, size_t errcap);
void if_video_player_audio_free(IllcaPcm *pcm);
#ifndef IF_HOST_VIDEO_TICK_DEFINED
#define IF_HOST_VIDEO_TICK_DEFINED
typedef struct { double current_time; double duration; double playback_rate; double volume; double buffered_start; double buffered_end; double frame_ts; double frame_dur; bool paused; bool ended; bool loop; bool muted; bool waiting; int ready_state; int width; int height; size_t presented_frames; size_t dropped_frames; size_t loops; } IllcaVideoPlayerState;
typedef struct { IllcaVideoPlayerState state; const uint8_t *rgba; bool presented; double audio_from_s; double audio_to_s; bool audio_wrapped; } IllcaVideoPlayerTick;
int if_video_player_play(IllcaVideoPlayer *player, char *err, size_t errcap);
int if_video_player_pause(IllcaVideoPlayer *player);
int if_video_player_set_rate(IllcaVideoPlayer *player, double rate);
int if_video_player_set_loop(IllcaVideoPlayer *player, bool loop);
int if_video_player_set_volume(IllcaVideoPlayer *player, double volume, bool muted);
int if_video_player_state(IllcaVideoPlayer *player, IllcaVideoPlayerState *out);
int if_video_player_tick(IllcaVideoPlayer *player, double host_dt_s, IllcaVideoPlayerTick *out, char *err, size_t errcap);
int if_video_player_audio_cursor(IllcaVideoPlayer *player, int sample_rate, size_t pcm_frames, size_t *out_offset, double *out_gain);
int if_webm_audio_decode(const uint8_t *data, size_t len, IllcaPcm *out, char *err, size_t errcap);
int if_webm_audio_decode_slice(const uint8_t *data, size_t len, double start_s, double duration_s, IllcaPcm *out, char *err, size_t errcap);
int if_audio_decode_slice_any(const uint8_t *data, size_t len, double start_s, double duration_s, IllcaPcm *out, int *format_out, char *err, size_t errcap);
typedef struct { double current_time; double duration; double playback_rate; double volume; double buffered_start; double buffered_end; double frame_ts; double audio_from_s; double audio_to_s; size_t presented_frames; size_t dropped_frames; size_t loops; int width; int height; int ready_state; int paused; int ended; int waiting; int presented; int audio_wrapped; } IllcaHostVideoTick;
#endif
int if_host_video_player_open(void);
void if_host_video_player_close(void);
int if_host_video_player_tick(double dt_s, uint8_t *rgba_buf, size_t rgba_cap, IllcaHostVideoTick *out);
int if_host_video_audio_info(int *out_rate, int *out_channels, size_t *out_frames);
size_t if_host_video_audio_copy(size_t from_frame, float *out, size_t cap_frames);
int if_host_video_audio_cursor(size_t *out_offset, double *out_gain);
size_t if_host_audio_tick(double dt_s);
int if_host_audio_info(int *out_rate, int *out_channels, size_t *out_frames);
size_t if_host_audio_copy(size_t from_frame, float *out, size_t cap_frames);
int if_host_audio_cursor(size_t *out_offset, double *out_gain);
typedef struct { int obu_type; int frame_type; bool show_frame; bool showable_frame; bool show_existing; int order_hint; int refresh_flags; int width; int height; int render_width; int render_height; int base_q_idx; int tile_cols; int tile_rows; size_t header_bits; size_t payload_len; size_t tile_bytes; int ref_valid_mask; int temporal_id; int spatial_id; } IllcaAv1WalkFrame;
int if_av1_walk(const uint8_t *data, size_t len, IllcaAv1WalkFrame *out, size_t cap, size_t *out_count);
typedef struct { int tile_start; int tile_end; int tile_count; size_t first_tile_len; size_t header_bytes; } IllcaAv1TileGroup;
int if_av1_parse_tile_group(const uint8_t *data, size_t len, int num_tiles, IllcaAv1TileGroup *out);
typedef struct { int tile_index; size_t offset; size_t len; } IllcaAv1TileSpan;
int if_av1_tile_spans(const uint8_t *data, size_t len, int num_tiles, int tile_cols_log2, int tile_rows_log2, IllcaAv1TileSpan *out, size_t cap, size_t *out_count, size_t *out_header_bytes);
int if_av1_symbol_decode_batch(const uint8_t *data, size_t len, uint16_t *cdf, size_t n, bool allow_update, int *out_symbols, size_t cap, int64_t *out_max_bits);
int if_av1_intra_predict(int mode, int w, int h, const uint8_t *above, const uint8_t *left, int corner, uint8_t *out, int stride);
int if_av1_intra_predict_ext(int mode, int angle_delta, int w, int h, const uint8_t *above, size_t above_len, const uint8_t *left, size_t left_len, int corner, uint8_t *out, int stride);
int if_av1_block_dims(int bsize, int *out_w, int *out_h);
int if_av1_tx_dims(int tx_size, int *out_w, int *out_h);
int if_av1_partition_subsize(int bsize, int partition, int *out_subsize, int *out_count);
int if_av1_inverse_transform(int tx_type, int w, int h, const int32_t *coeffs, int coeff_stride, int32_t *out, int out_stride);
int if_av1_reconstruct_block(int mode, int angle_delta, int w, int h, const uint8_t *above, size_t above_len, const uint8_t *left, size_t left_len, int corner, int tx_type, const int32_t *coeffs, int coeff_stride, uint8_t *out, int out_stride);
int if_av1_cdf_init(uint16_t *cdf, size_t n);
int if_av1_dequant_level(int32_t level, int32_t quant, int shift, int32_t *out);
int if_av1_loop_filter_edge(uint8_t *pixels, int stride, int count, bool vertical_edge, int limit, int blimit, int thresh);
int if_av1_cdef_block(const uint8_t *src, int src_stride, int w, int h, int pri_strength, int sec_strength, int damping, int direction, uint8_t *out, int out_stride);
int if_av1_wiener_filter(const uint8_t *src, int src_stride, int w, int h, const int32_t *h_taps, const int32_t *v_taps, uint8_t *out, int out_stride);
int if_av1_coeff_level_decode(const uint8_t *data, size_t len, uint16_t *base_cdf, size_t base_n, uint16_t *br_cdf, size_t br_n, int32_t quant, int shift, int32_t *out_levels, size_t cap, size_t *out_nonzero, int64_t *out_max_bits);
int if_av1_integer_inverse_transform(int n, const int32_t *coeffs, int coeff_stride, int32_t *out, int out_stride);
int if_av1_filter_plane(uint8_t *pixels, int stride, int w, int h, int lf_limit, int lf_blimit, int lf_thresh, int cdef_pri, int cdef_sec, int cdef_damping, int cdef_dir, const int32_t *wiener_h, const int32_t *wiener_v, uint8_t *scratch, int scratch_stride);
int if_av1_scan_order(int w, int h, int *out_xs, int *out_ys, size_t cap, size_t *out_count);
int if_av1_eob_class(int eob, int max_eob, int *out_pt, int *out_extra_bits, int *out_base);
int if_av1_coeff_context(const int32_t *levels, int w, int h, int x, int y, int *out_ctx);
int if_av1_decode_intra_block_scan(const uint8_t *data, size_t len, uint16_t *eob_cdf, size_t eob_n, uint16_t *base_cdfs, size_t base_n, size_t ctx_count, uint16_t *br_cdf, size_t br_n, int32_t quant, int shift, int mode, int angle_delta, int w, int h, const uint8_t *above, const uint8_t *left, int corner, uint8_t *out, int out_stride, int *out_eob, size_t *out_nonzero, int64_t *out_max_bits);
int if_av1_prior_cdf(int kind, uint16_t *cdf, size_t n);
int if_av1_quant_from_qindex(int qindex, int32_t *out_dc, int32_t *out_ac);
int if_av1_decode_intra_tile(const uint8_t *data, size_t len, uint16_t *eob_cdf, size_t eob_n, uint16_t *base_cdfs, size_t base_n, size_t ctx_count, uint16_t *br_cdf, size_t br_n, int32_t quant, int shift, int mode, int angle_delta, int block, int plane_w, int plane_h, uint8_t *out, int out_stride, uint8_t *scratch, int scratch_stride, int lf_limit, int lf_blimit, int lf_thresh, int cdef_pri, int cdef_sec, int cdef_damping, int cdef_dir, size_t *out_blocks, size_t *out_nonzero, int64_t *out_max_bits);
int if_av1_coeff_context2(const int32_t *levels, int w, int h, int x, int y, int plane, int tx_class, int *out_ctx);
int if_av1_decode_intra_frame(const uint8_t *data, size_t len, int qindex, int block, int width, int height, int sub_x, int sub_y, int y_mode, int uv_mode, int angle_delta, uint8_t *y_out, int y_stride, uint8_t *u_out, int u_stride, uint8_t *v_out, int v_stride, uint8_t *scratch, int scratch_stride, int lf_limit, int lf_blimit, int lf_thresh, int cdef_pri, int cdef_sec, int cdef_damping, int cdef_dir, size_t *out_blocks, size_t *out_nonzero, int64_t *out_max_bits);
int if_av1_quant_from_qindex_delta(int qindex, int dc_delta, int ac_delta, int32_t *out_dc, int32_t *out_ac);
int if_av1_context_prior_cdf(int kind, int ctx, uint16_t *cdf, size_t n);
int if_av1_sgr_filter(const uint8_t *src, int src_stride, int w, int h, int radius, int eps, int strength, uint8_t *out, int out_stride);
int if_av1_quant_table(int32_t *dc_out, int32_t *ac_out, size_t cap);
int if_av1_restore_plane(uint8_t *pixels, int stride, int w, int h, int mode, int lf_limit, int lf_blimit, int lf_thresh, int cdef_pri, int cdef_sec, int cdef_damping, int cdef_dir, const int32_t *wiener_h, const int32_t *wiener_v, int sgr_radius, int sgr_eps, int sgr_strength, uint8_t *scratch, int scratch_stride);
int if_av1_decode_tile_group_frame(const uint8_t *data, size_t len, int num_tiles, int tile_cols_log2, int tile_rows_log2, int qindex, int block, int width, int height, int sub_x, int sub_y, int y_mode, int uv_mode, int angle_delta, uint8_t *y_out, int y_stride, uint8_t *u_out, int u_stride, uint8_t *v_out, int v_stride, uint8_t *scratch, int scratch_stride, int lf_limit, int lf_blimit, int lf_thresh, int cdef_pri, int cdef_sec, int cdef_damping, int cdef_dir, size_t *out_tiles, size_t *out_blocks, size_t *out_nonzero, int64_t *out_max_bits);
typedef struct { bool keyframe; int version; bool show_frame; size_t first_partition_size; int width; int height; int horiz_scale; int vert_scale; int color_space; bool clamp_type; bool segmentation_enabled; bool filter_type; int filter_level; int sharpness; int quant_index; int y_dc_delta; int y2_dc_delta; int y2_ac_delta; int uv_dc_delta; int uv_ac_delta; } IllcaVp8Info;
int if_vp8_parse_frame(const uint8_t *data, size_t len, IllcaVp8Info *info);
typedef struct AmWaContext AmWaContext;
typedef struct AmWaBuffer AmWaBuffer;
typedef enum {
    AM_WA_NODE_DESTINATION = 0,
    AM_WA_NODE_GAIN = 1,
    AM_WA_NODE_OSCILLATOR = 2,
    AM_WA_NODE_BUFFER_SOURCE = 3,
    AM_WA_NODE_ANALYSER = 4,
    AM_WA_NODE_BIQUAD = 5,
    AM_WA_NODE_DELAY = 6,
    AM_WA_NODE_COMPRESSOR = 7,
    AM_WA_NODE_CONVOLVER = 8,
    AM_WA_NODE_CHANNEL_MERGER = 9,
    AM_WA_NODE_CHANNEL_SPLITTER = 10,
    AM_WA_NODE_STEREO_PANNER = 11,
    AM_WA_NODE_PANNER = 12,
    AM_WA_NODE_WAVESHAPER = 13,
    AM_WA_NODE_CONSTANT_SOURCE = 14,
    AM_WA_NODE_IIR = 15,
    AM_WA_NODE_EXTERNAL_SOURCE = 16,
    AM_WA_NODE_SCRIPT_PROCESSOR = 17,
    AM_WA_NODE_STREAM_DESTINATION = 18
} AmWaNodeKind;
typedef enum {
    AM_WA_PARAM_PRIMARY = 0,
    AM_WA_PARAM_DETUNE_OR_KNEE = 1,
    AM_WA_PARAM_Q_OR_RATIO = 2,
    AM_WA_PARAM_BIQUAD_GAIN_OR_ATTACK = 3,
    AM_WA_PARAM_RELEASE = 4,
    AM_WA_PARAM_POSITION_X = 0,
    AM_WA_PARAM_POSITION_Y = 1,
    AM_WA_PARAM_POSITION_Z = 2,
    AM_WA_PARAM_ORIENTATION_X = 3,
    AM_WA_PARAM_ORIENTATION_Y = 4,
    AM_WA_PARAM_ORIENTATION_Z = 5
} AmWaParamSlot;
typedef enum {
    AM_WA_AUTOMATION_SET_VALUE = 1,
    AM_WA_AUTOMATION_LINEAR_RAMP = 2,
    AM_WA_AUTOMATION_EXPONENTIAL_RAMP = 3,
    AM_WA_AUTOMATION_SET_TARGET = 4
} AmWaAutomationKind;
AmWaBuffer *if_wa_buffer_create(int channels, size_t frames, int sample_rate);
void if_wa_buffer_destroy(AmWaBuffer *buffer);
int if_wa_buffer_info(const AmWaBuffer *buffer, int *channels, size_t *frames, int *sample_rate, double *duration);
int if_wa_buffer_read_channel(const AmWaBuffer *buffer, int channel, float *out, size_t frames, size_t offset);
int if_wa_buffer_write_channel(AmWaBuffer *buffer, int channel, const float *data, size_t frames, size_t offset);
AmWaContext *if_wa_context_create(int sample_rate, bool offline);
void if_wa_context_destroy(AmWaContext *ctx);
int if_wa_context_sample_rate(const AmWaContext *ctx);
int if_wa_context_state(const AmWaContext *ctx);
double if_wa_context_current_time(const AmWaContext *ctx);
uint32_t if_wa_context_destination(const AmWaContext *ctx);
int if_wa_context_resume(AmWaContext *ctx);
int if_wa_context_suspend(AmWaContext *ctx);
int if_wa_context_close(AmWaContext *ctx);
int if_wa_decode_audio_data(AmWaContext *ctx, const uint8_t *data, size_t len, AmWaBuffer **out_buffer, char *err, size_t errcap);
uint32_t if_wa_create_node(AmWaContext *ctx, int kind, double option_a, double option_b);
int if_wa_node_destroy(AmWaContext *ctx, uint32_t node_id);
int if_wa_node_kind(AmWaContext *ctx, uint32_t node_id);
int if_wa_node_set_channel(AmWaContext *ctx, uint32_t node_id, int count, int mode, int interpretation);
int if_wa_node_channel(AmWaContext *ctx, uint32_t node_id, int *count, int *mode, int *interpretation);
int if_wa_connect(AmWaContext *ctx, uint32_t src_id, uint32_t dst_id, int src_output, int dst_input);
int if_wa_disconnect(AmWaContext *ctx, uint32_t src_id, uint32_t dst_id, int src_output, int dst_input);
int if_wa_param_set_value(AmWaContext *ctx, uint32_t node_id, int slot, double value);
double if_wa_param_value(AmWaContext *ctx, uint32_t node_id, int slot);
int if_wa_param_automate(AmWaContext *ctx, uint32_t node_id, int slot, int kind, double value, double time, double time_constant);
int if_wa_param_set_value_curve(AmWaContext *ctx, uint32_t node_id, int slot, const double *values, size_t len, double start_time, double duration);
int if_wa_param_cancel(AmWaContext *ctx, uint32_t node_id, int slot, double time, bool hold);
int if_wa_node_set_buffer(AmWaContext *ctx, uint32_t node_id, AmWaBuffer *buffer);
int if_wa_node_set_loop(AmWaContext *ctx, uint32_t node_id, bool loop, double loop_start, double loop_end);
int if_wa_node_start(AmWaContext *ctx, uint32_t node_id, double when, double offset, double duration);
int if_wa_node_stop(AmWaContext *ctx, uint32_t node_id, double when);
bool if_wa_node_ended(AmWaContext *ctx, uint32_t node_id);
int if_wa_node_set_oscillator_type(AmWaContext *ctx, uint32_t node_id, int osc_type);
int if_wa_node_set_periodic_wave(AmWaContext *ctx, uint32_t node_id, const double *real, const double *imag, size_t len, bool normalize);
int if_wa_node_set_biquad_type(AmWaContext *ctx, uint32_t node_id, int filter_type);
int if_wa_biquad_frequency_response(AmWaContext *ctx, uint32_t node_id, const double *frequencies, size_t len, double *magnitude, double *phase);
int if_wa_node_set_analyser(AmWaContext *ctx, uint32_t node_id, size_t fft_size, double min_decibels, double max_decibels, double smoothing);
int if_wa_node_set_convolver_normalize(AmWaContext *ctx, uint32_t node_id, bool normalize);
int if_wa_node_set_waveshaper(AmWaContext *ctx, uint32_t node_id, const float *curve, size_t len, int oversample);
int if_wa_node_set_iir(AmWaContext *ctx, uint32_t node_id, const double *feedforward, const double *feedback, size_t len);
int if_wa_iir_frequency_response(AmWaContext *ctx, uint32_t node_id, const double *frequencies, size_t len, double *magnitude, double *phase);
int if_wa_node_set_panner(AmWaContext *ctx, uint32_t node_id, int model, int distance_model, double ref_distance, double max_distance, double rolloff, double cone_inner, double cone_outer, double cone_outer_gain);
double if_wa_node_reduction(AmWaContext *ctx, uint32_t node_id);
size_t if_wa_render(AmWaContext *ctx, float *out, size_t frames, int channels);
int if_wa_render_offline(AmWaContext *ctx, int channels, size_t frames, AmWaBuffer **out_buffer);
int if_wa_node_push_pcm(AmWaContext *ctx, uint32_t node_id, const float *data, size_t frames, int channels);
size_t if_wa_node_read_capture(AmWaContext *ctx, uint32_t node_id, float *out, size_t frames, int channels);
size_t if_wa_node_capture_frames(AmWaContext *ctx, uint32_t node_id);
int if_wa_analyser_frequency_data(AmWaContext *ctx, uint32_t node_id, float *out, size_t len, bool byte_data);
int if_wa_analyser_time_data(AmWaContext *ctx, uint32_t node_id, float *out, size_t len, bool byte_data);
#ifdef __cplusplus
}
#endif
#endif
