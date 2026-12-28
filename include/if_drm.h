#ifndef IF_DRM_H
#define IF_DRM_H
#include "illca.h"
#ifdef __cplusplus
extern "C" {
#endif

#define IF_DRM_KEY_LEN 16
#define IF_DRM_KID_LEN 16
#define IF_DRM_WRAPPED_KEY_LEN 24
#define IF_DRM_LICENSE_LEN 156
#define IF_DRM_LICENSE_V2_LEN 232
#define IF_DRM_SIG_ED25519 1
#define IF_DRM_SIG_ECDSA_P256_SHA256 2
#define IF_DRM_SIG_RSA_PKCS1_SHA256 3
#define IF_DRM_SIG_RSA_PSS_SHA256 4
#define IF_DRM_MAX_LICENSE_LEN 1536
#define IF_DRM_MAX_ISSUER_PUBKEY_LEN 544
#define IF_DRM_MAX_ISSUERS 8
#define IF_DRM_MAX_ISSUERS_V3 16
#define IF_DRM_MAX_REVOKED_IDS 32
#define IF_DRM_MAX_TRUST_LIST_LEN 16384
#define IF_DRM_MAX_CLEARKEY_KEYS 16
#define IF_DRM_MAX_PSSH_KIDS 16
#define IF_DRM_MAX_SESSIONS 8
#define IF_DRM_MAX_KEYS_PER_SESSION 16
#define IF_DRM_SESSION_ID_LEN 24

#define IF_DRM_ERR_FORMAT (-30)
#define IF_DRM_ERR_SIGNATURE (-31)
#define IF_DRM_ERR_EXPIRED (-32)
#define IF_DRM_ERR_NOT_YET_VALID (-33)
#define IF_DRM_ERR_REVOKED (-34)
#define IF_DRM_ERR_POLICY (-35)
#define IF_DRM_ERR_UNWRAP (-36)
#define IF_DRM_ERR_DEVICE (-37)
#define IF_DRM_ERR_NO_KEY (-38)
#define IF_DRM_ERR_BUFFER (-39)
#define IF_DRM_ERR_NO_ROUTE (-40)
#define IF_DRM_ERR_STORAGE (-41)

#define IF_DRM_INIT_MASK_CENC 1u
#define IF_DRM_INIT_MASK_KEYIDS 2u
#define IF_DRM_INIT_MASK_WEBM 4u

#define IF_DRM_PLAN_NONE 0
#define IF_DRM_PLAN_RAW_CORE 1
#define IF_DRM_PLAN_RAW_PLATFORM 2
#define IF_DRM_PLAN_SECURE_DECODE 3

#define IF_DRM_MAX_PERSISTED_BLOB 32768
#define IF_DRM_KEYSTORE_ALIAS_MAX 64

#define IF_DRM_SCHEME_CENC 1u
#define IF_DRM_SCHEME_CBCS 2u

#define IF_DRM_SESSION_TEMPORARY 1u
#define IF_DRM_SESSION_PERSISTENT_LICENSE 2u
#define IF_DRM_SESSION_PERSISTENT_USAGE_RECORD 4u

#define IF_DRM_CAP_DECRYPT_IN_CORE 1u
#define IF_DRM_CAP_BRIDGE_ONLY 2u
#define IF_DRM_CAP_CLEARKEY_JSON 4u
#define IF_DRM_CAP_WRAPPED_LICENSE 8u
#define IF_DRM_CAP_PERSISTENT 16u
#define IF_DRM_CAP_DISTINCTIVE_ID 32u

#define IF_DRM_ROBUSTNESS_SW 1
#define IF_DRM_ROBUSTNESS_HW_CRYPTO 2
#define IF_DRM_ROBUSTNESS_HW_DECODE 3
#define IF_DRM_ROBUSTNESS_HW_ALL 4

#define IF_DRM_POLICY_PERSISTENT 1u
#define IF_DRM_POLICY_OFFLINE 2u
#define IF_DRM_POLICY_HDCP_REQUIRED 4u
#define IF_DRM_POLICY_OUTPUT_PROTECTION 8u

#define IF_DRM_ROUTE_NONE 0
#define IF_DRM_ROUTE_CORE 1
#define IF_DRM_ROUTE_PLATFORM 2
#define IF_DRM_ROUTE_CORE_OR_PLATFORM 3

#define IF_DRM_INIT_CENC 0
#define IF_DRM_INIT_KEYIDS 1
#define IF_DRM_INIT_WEBM 2

#define IF_DRM_MSG_LICENSE_REQUEST 0
#define IF_DRM_MSG_LICENSE_RENEWAL 1
#define IF_DRM_MSG_LICENSE_RELEASE 2
#define IF_DRM_MSG_INDIVIDUALIZATION 3

#define IF_DRM_KEY_USABLE 0
#define IF_DRM_KEY_INTERNAL_ERROR 1
#define IF_DRM_KEY_EXPIRED 2
#define IF_DRM_KEY_OUTPUT_RESTRICTED 3
#define IF_DRM_KEY_OUTPUT_DOWNSCALED 4
#define IF_DRM_KEY_STATUS_PENDING 5
#define IF_DRM_KEY_RELEASED 6

#define IF_DRM_DECRYPT_SECURE_DECODE_ONLY 0
#define IF_DRM_DECRYPT_RAW 1

typedef struct {
    const char *key_system;
    const char *alias;
    const char *name;
    uint8_t system_id[16];
    uint32_t schemes;
    uint32_t session_types;
    uint32_t caps;
    int max_robustness;
    const char *license_format;
    int route_kind;
    uint32_t init_data_types;
} IllcaDrmKeySystem;

int if_drm_key_system_count(void);
const IllcaDrmKeySystem *if_drm_key_system_at(int index);
const IllcaDrmKeySystem *if_drm_key_system_find(const char *key_system);
const IllcaDrmKeySystem *if_drm_key_system_find_by_system_id(const uint8_t system_id[16]);
int if_drm_key_system_supports(const char *key_system, uint32_t scheme,
                                     uint32_t session_type, int robustness);

typedef struct {
    size_t clear_bytes;
    size_t protected_bytes;
} IllcaDrmSubsample;

int if_drm_cenc_crypt(const uint8_t key[16], const uint8_t *iv, size_t iv_len,
                            const uint8_t *in, uint8_t *out, size_t len,
                            const IllcaDrmSubsample *subsamples, size_t subsample_count);
int if_drm_cbcs_decrypt(const uint8_t key[16], const uint8_t *iv, size_t iv_len,
                              uint32_t crypt_byte_block, uint32_t skip_byte_block,
                              const uint8_t *in, uint8_t *out, size_t len,
                              const IllcaDrmSubsample *subsamples, size_t subsample_count);
int if_drm_cbcs_encrypt(const uint8_t key[16], const uint8_t *iv, size_t iv_len,
                              uint32_t crypt_byte_block, uint32_t skip_byte_block,
                              const uint8_t *in, uint8_t *out, size_t len,
                              const IllcaDrmSubsample *subsamples, size_t subsample_count);
int if_drm_decrypt_with_key(const uint8_t key[16], uint32_t scheme,
                                  const uint8_t *iv, size_t iv_len,
                                  uint32_t crypt_byte_block, uint32_t skip_byte_block,
                                  const uint8_t *in, uint8_t *out, size_t len,
                                  const IllcaDrmSubsample *subsamples, size_t subsample_count);

int if_drm_key_wrap(const uint8_t kek[16], const uint8_t key[16], uint8_t wrapped[24]);
int if_drm_key_unwrap(const uint8_t kek[16], const uint8_t wrapped[24], uint8_t key[16]);

typedef struct IllcaDrmDevice IllcaDrmDevice;
struct IllcaDrmDevice {
    void *ctx;
    int (*unwrap_key)(void *ctx, const uint8_t wrapped[24], uint8_t key[16]);
    int (*wrap_key)(void *ctx, const uint8_t key[16], uint8_t wrapped[24]);
    int (*verify_signature)(void *ctx, const uint8_t *data, size_t data_len,
                            const uint8_t signature[32]);
    int (*sign)(void *ctx, const uint8_t *data, size_t data_len, uint8_t signature[32]);
    int (*device_id)(void *ctx, uint8_t out[16]);
};

typedef struct {
    uint8_t kek[16];
    uint8_t issuer_key[32];
    uint8_t id[16];
    int has_issuer_key;
    int has_kek;
    int has_device_id;
} IllcaDrmSoftwareDevice;

void if_drm_software_device_init(IllcaDrmSoftwareDevice *dev,
                                       const uint8_t kek[16],
                                       const uint8_t issuer_key_or_null[32],
                                       const uint8_t device_id_or_null[16],
                                       IllcaDrmDevice *out);
void if_drm_software_device_wipe(IllcaDrmSoftwareDevice *dev);

typedef struct {
    int present;
    int hardware_backed;
    int secure_element;
    int attested;
    int user_auth_required;
    int wrap_in_hardware;
    int sign_in_hardware;
    int can_wrap;
    int can_sign;
    char name[32];
    char mechanism[96];
} IllcaDrmKeystoreCaps;

typedef struct IllcaDrmKeystoreHost IllcaDrmKeystoreHost;
struct IllcaDrmKeystoreHost {
    void *ctx;
    const char *name;
    int (*probe)(void *ctx, const char *alias, IllcaDrmKeystoreCaps *caps_out);
    int (*unwrap_key)(void *ctx, const char *alias, const uint8_t wrapped[24], uint8_t key[16]);
    int (*wrap_key)(void *ctx, const char *alias, const uint8_t key[16], uint8_t wrapped[24]);
    int (*sign)(void *ctx, const char *alias, const uint8_t *data, size_t data_len,
                uint8_t signature[32]);
    int (*verify_signature)(void *ctx, const char *alias, const uint8_t *data, size_t data_len,
                            const uint8_t signature[32]);
    int (*device_id)(void *ctx, uint8_t out[16]);
};

typedef struct {
    IllcaDrmKeystoreHost host;
    char alias[IF_DRM_KEYSTORE_ALIAS_MAX];
    IllcaDrmKeystoreCaps caps;
} IllcaDrmKeystoreDevice;

int if_drm_keystore_device_init(IllcaDrmKeystoreHost *host, const char *alias_or_null,
                                      IllcaDrmKeystoreDevice *state,
                                      IllcaDrmDevice *out,
                                      IllcaDrmKeystoreCaps *caps_out);

typedef struct IllcaDrmStorage IllcaDrmStorage;
struct IllcaDrmStorage {
    void *ctx;
    int (*load)(void *ctx, const char *session_id, uint8_t *out, size_t out_cap, size_t *out_len);
    int (*store)(void *ctx, const char *session_id, const uint8_t *data, size_t data_len);
    int (*erase)(void *ctx, const char *session_id);
};

typedef struct {
    char dir[512];
} IllcaDrmFileStorage;

int if_drm_file_storage_init(IllcaDrmFileStorage *fs, const char *dir,
                                   IllcaDrmStorage *out);

typedef struct {
    uint8_t kid[16];
    uint8_t license_id[16];
    uint8_t issuer_id[16];
    uint8_t device_id[16];
    uint64_t not_before;
    uint64_t expires;
    uint32_t policy_flags;
    uint32_t max_width;
    uint32_t max_height;
    uint32_t scheme;
} IllcaDrmLicenseInfo;

typedef struct {
    uint64_t now;
    uint32_t require_policy_flags;
    uint32_t width;
    uint32_t height;
    int hdcp_active;
    int output_protected;
    const uint8_t (*revoked_license_ids)[16];
    size_t revoked_license_count;
    const uint8_t (*revoked_kids)[16];
    size_t revoked_kid_count;
} IllcaDrmVerifyOptions;

int if_drm_license_issue(IllcaDrmDevice *issuer, const IllcaDrmLicenseInfo *info,
                               const uint8_t content_key[16],
                               uint8_t out[IF_DRM_LICENSE_LEN]);
int if_drm_license_verify(IllcaDrmDevice *device, const uint8_t *license,
                                size_t license_len, const IllcaDrmVerifyOptions *options,
                                IllcaDrmLicenseInfo *info_out, uint8_t content_key_out[16]);

typedef struct {
    uint8_t issuer_id[16];
    uint8_t public_key[32];
    uint32_t key_epoch;
    uint64_t not_before;
    uint64_t expires;
    int revoked;
} IllcaDrmIssuerKey;

typedef struct {
    IllcaDrmVerifyOptions base;
    const IllcaDrmIssuerKey *issuers;
    size_t issuer_count;
    uint32_t min_key_epoch;
} IllcaDrmVerifyOptionsV2;

typedef struct {
    IllcaDrmLicenseInfo info;
    uint32_t key_epoch;
    uint64_t issued_at;
    uint8_t issuer_public_key[32];
    int sig_alg;
} IllcaDrmLicenseInfoV2;

int if_drm_issuer_public_key(const uint8_t seed[32], uint8_t public_key_out[32]);
int if_drm_license_issue_v2(IllcaDrmDevice *device, const uint8_t issuer_seed[32],
                                  const IllcaDrmLicenseInfo *info, uint32_t key_epoch,
                                  uint64_t issued_at, const uint8_t content_key[16],
                                  uint8_t out[IF_DRM_LICENSE_V2_LEN],
                                  uint8_t issuer_public_key_out[32]);
int if_drm_license_verify_v2(IllcaDrmDevice *device, const uint8_t *license,
                                   size_t license_len, const IllcaDrmVerifyOptionsV2 *options,
                                   IllcaDrmLicenseInfoV2 *info_out, uint8_t content_key_out[16]);
int if_drm_license_verify_any(IllcaDrmDevice *device, const uint8_t *license,
                                    size_t license_len, const IllcaDrmVerifyOptionsV2 *options,
                                    IllcaDrmLicenseInfo *info_out, uint8_t content_key_out[16]);

typedef struct {
    uint8_t issuer_id[16];
    int sig_alg;
    uint32_t key_epoch;
    uint64_t not_before;
    uint64_t expires;
    int revoked;
    size_t public_key_len;
    uint8_t public_key[IF_DRM_MAX_ISSUER_PUBKEY_LEN];
} IllcaDrmIssuerKeyV3;

typedef struct {
    IllcaDrmVerifyOptions base;
    const IllcaDrmIssuerKey *issuers;
    size_t issuer_count;
    const IllcaDrmIssuerKeyV3 *issuers_v3;
    size_t issuer_v3_count;
    uint32_t min_key_epoch;
} IllcaDrmVerifyOptionsV3;

typedef struct {
    IllcaDrmLicenseInfo info;
    uint32_t key_epoch;
    uint64_t issued_at;
    int sig_alg;
    size_t issuer_public_key_len;
    uint8_t issuer_public_key[IF_DRM_MAX_ISSUER_PUBKEY_LEN];
} IllcaDrmLicenseInfoV3;

typedef struct {
    int sig_alg;
    const uint8_t *private_key;
    size_t private_key_len;
    const uint8_t *public_key;
    size_t public_key_len;
} IllcaDrmIssuerSigningKey;

int if_drm_ecdsa_p256_public_key(const uint8_t private_key[32], uint8_t public_key_out[65]);
int if_drm_license_issue_v3(IllcaDrmDevice *device,
                                  const IllcaDrmIssuerSigningKey *signing_key,
                                  const IllcaDrmLicenseInfo *info, uint32_t key_epoch,
                                  uint64_t issued_at, const uint8_t content_key[16],
                                  uint8_t *out, size_t out_cap, size_t *out_len);
int if_drm_license_verify_v3(IllcaDrmDevice *device, const uint8_t *license,
                                   size_t license_len, const IllcaDrmVerifyOptionsV3 *options,
                                   IllcaDrmLicenseInfoV3 *info_out, uint8_t content_key_out[16]);
int if_drm_license_verify_any_v3(IllcaDrmDevice *device, const uint8_t *license,
                                       size_t license_len, const IllcaDrmVerifyOptionsV3 *options,
                                       IllcaDrmLicenseInfo *info_out, uint8_t content_key_out[16]);
int if_drm_license_length(const uint8_t *license, size_t available, size_t *length_out);
int if_drm_license_kid(const uint8_t *license, size_t license_len, uint8_t kid_out[16]);
int if_drm_issuer_key_v3_from_ed25519(const IllcaDrmIssuerKey *legacy,
                                            IllcaDrmIssuerKeyV3 *out);

typedef struct {
    uint64_t generation;
    uint64_t issued_at;
    uint64_t expires;
    uint32_t min_key_epoch;
    int root_sig_alg;
    size_t issuer_count;
    size_t revoked_license_count;
    size_t revoked_kid_count;
} IllcaDrmTrustListInfo;

int if_drm_trust_list_build(const IllcaDrmIssuerSigningKey *root_key,
                                  uint64_t generation, uint64_t issued_at, uint64_t expires,
                                  uint32_t min_key_epoch,
                                  const IllcaDrmIssuerKeyV3 *issuers, size_t issuer_count,
                                  const uint8_t (*revoked_license_ids)[16], size_t revoked_license_count,
                                  const uint8_t (*revoked_kids)[16], size_t revoked_kid_count,
                                  uint8_t *out, size_t out_cap, size_t *out_len);
int if_drm_trust_list_verify(int root_sig_alg, const uint8_t *root_public_key,
                                   size_t root_public_key_len, const uint8_t *blob, size_t blob_len,
                                   uint64_t now, uint64_t min_generation,
                                   IllcaDrmTrustListInfo *info_out,
                                   IllcaDrmIssuerKeyV3 *issuers_out, size_t issuer_cap,
                                   size_t *issuer_count_out,
                                   uint8_t (*revoked_license_ids_out)[16], size_t revoked_license_cap,
                                   size_t *revoked_license_count_out,
                                   uint8_t (*revoked_kids_out)[16], size_t revoked_kid_cap,
                                   size_t *revoked_kid_count_out);

typedef struct {
    uint8_t kid[16];
    size_t kid_len;
    uint8_t key[16];
} IllcaDrmClearKey;

int if_drm_clearkey_parse(const char *json, size_t json_len,
                                IllcaDrmClearKey *keys, size_t key_cap, size_t *key_count);
int if_drm_base64url_decode(const char *in, size_t in_len, uint8_t *out, size_t out_cap,
                                  size_t *out_len);
int if_drm_base64url_encode(const uint8_t *in, size_t in_len, char *out, size_t out_cap,
                                  size_t *out_len);

typedef struct {
    uint8_t system_id[16];
    uint8_t kids[IF_DRM_MAX_PSSH_KIDS][16];
    size_t kid_count;
    size_t data_offset;
    size_t data_len;
    uint32_t version;
} IllcaDrmPssh;

int if_drm_pssh_parse(const uint8_t *box, size_t box_len, IllcaDrmPssh *out);
int if_drm_pssh_extract_kids(const uint8_t *box, size_t box_len,
                                   uint8_t (*kids)[16], size_t kid_cap, size_t *kid_count);
int if_drm_init_data_kids(const char *key_system_or_null, int init_data_type,
                                const uint8_t *init_data, size_t init_data_len,
                                uint8_t (*kids)[16], size_t *kid_lens,
                                size_t kid_cap, size_t *kid_count);
void if_drm_wipe(void *ptr, size_t len);

typedef struct {
    void *ctx;
    void (*on_session_message)(void *ctx, const char *session_id, int message_type,
                               const uint8_t *message, size_t message_len);
    void (*on_keys_change)(void *ctx, const char *session_id,
                           const uint8_t *kid, size_t kid_len, int key_status);
    void (*on_expiration_change)(void *ctx, const char *session_id,
                                 uint64_t expires_unix_seconds);
} IllcaDrmHost;

typedef struct IllcaDrmCore IllcaDrmCore;

IllcaDrmCore *if_drm_core_new(const char *key_system, const IllcaDrmHost *host,
                                       IllcaDrmDevice *device, uint64_t now_unix_seconds);
void if_drm_core_destroy(IllcaDrmCore *core);
void if_drm_core_set_time(IllcaDrmCore *core, uint64_t now_unix_seconds);
int if_drm_core_set_verify_options(IllcaDrmCore *core,
                                         const IllcaDrmVerifyOptions *options);
int if_drm_core_set_issuers(IllcaDrmCore *core, const IllcaDrmIssuerKey *issuers,
                                  size_t issuer_count, uint32_t min_key_epoch);
int if_drm_core_set_issuers_v3(IllcaDrmCore *core, const IllcaDrmIssuerKeyV3 *issuers,
                                     size_t issuer_count, uint32_t min_key_epoch);
uint64_t if_drm_core_trust_generation(const IllcaDrmCore *core);
int if_drm_core_apply_trust_list(IllcaDrmCore *core, int root_sig_alg,
                                       const uint8_t *root_public_key, size_t root_public_key_len,
                                       const uint8_t *blob, size_t blob_len, uint64_t now,
                                       uint64_t min_generation, IllcaDrmTrustListInfo *info_out);
int if_drm_core_create_session(IllcaDrmCore *core, uint32_t session_type,
                                     int init_data_type, const uint8_t *init_data,
                                     size_t init_data_len,
                                     char *session_id_out, size_t session_id_cap,
                                     uint8_t *message_out, size_t message_cap,
                                     size_t *message_len, int *message_type);
int if_drm_core_update_session(IllcaDrmCore *core, const char *session_id,
                                     const uint8_t *response, size_t response_len);
int if_drm_core_close_session(IllcaDrmCore *core, const char *session_id);
int if_drm_core_remove_session(IllcaDrmCore *core, const char *session_id);
int if_drm_core_decrypt(IllcaDrmCore *core, const char *session_id_or_null,
                              const uint8_t *kid, size_t kid_len,
                              const uint8_t *iv, size_t iv_len, uint32_t scheme,
                              uint32_t crypt_byte_block, uint32_t skip_byte_block,
                              const uint8_t *in, uint8_t *out, size_t len,
                              const IllcaDrmSubsample *subsamples, size_t subsample_count);
int if_drm_core_distinctive_id(IllcaDrmCore *core, uint8_t out[16]);
int if_drm_core_key_status(IllcaDrmCore *core, const char *session_id,
                                 const uint8_t *kid, size_t kid_len,
                                 int *status_out, uint64_t *expires_out);
size_t if_drm_core_session_count(const IllcaDrmCore *core);

typedef struct {
    const uint8_t (*extra_kids)[16];
    const size_t *extra_kid_lens;
    size_t extra_kid_count;
} IllcaDrmCreateOptions;

int if_drm_core_create_session_ex(IllcaDrmCore *core, uint32_t session_type,
                                        int init_data_type, const uint8_t *init_data,
                                        size_t init_data_len,
                                        const IllcaDrmCreateOptions *options_or_null,
                                        char *session_id_out, size_t session_id_cap,
                                        uint8_t *message_out, size_t message_cap,
                                        size_t *message_len, int *message_type);
int if_drm_core_set_storage(IllcaDrmCore *core, const IllcaDrmStorage *storage_or_null);
int if_drm_core_load_session(IllcaDrmCore *core, const char *session_id);
int if_drm_core_flush_session(IllcaDrmCore *core, const char *session_id);
int if_drm_core_remove_session_ex(IllcaDrmCore *core, const char *session_id,
                                        uint8_t *message_out, size_t message_cap,
                                        size_t *message_len, int *message_type);

typedef struct {
    uint8_t kid[16];
    size_t kid_len;
    int status;
    uint64_t expires;
} IllcaDrmKeyStatusEntry;

int if_drm_core_session_keys(IllcaDrmCore *core, const char *session_id,
                                   IllcaDrmKeyStatusEntry *entries, size_t entry_cap,
                                   size_t *entry_count);

typedef struct {
    uint64_t created;
    uint64_t first_use;
    uint64_t last_use;
    uint64_t decrypt_count;
    uint64_t decrypt_bytes;
} IllcaDrmSessionUsage;

int if_drm_core_session_usage(IllcaDrmCore *core, const char *session_id,
                                    IllcaDrmSessionUsage *out);
int if_drm_core_session_type(IllcaDrmCore *core, const char *session_id,
                                   uint32_t *session_type_out);
int if_drm_core_wipe_session_keys(IllcaDrmCore *core, const char *session_id);

typedef struct {
    int present;
    uint32_t schemes;
    uint32_t session_types;
    int max_robustness;
    int security_level;
    char security_level_name[32];
    int hdcp_max;
    int persistent;
    int distinctive_id;
    int decrypt_mode;
} IllcaDrmPlatformCaps;

typedef struct IllcaDrmPlatformHost IllcaDrmPlatformHost;
struct IllcaDrmPlatformHost {
    void *ctx;
    const char *name;
    int (*probe)(void *ctx, const char *key_system, IllcaDrmPlatformCaps *caps_out);
    int (*open_session)(void *ctx, const char *key_system, uint32_t session_type,
                        int init_data_type, const uint8_t *init_data, size_t init_data_len,
                        void **session_out, uint8_t *message_out, size_t message_cap,
                        size_t *message_len, int *message_type);
    int (*update_session)(void *ctx, void *session, const uint8_t *response, size_t response_len);
    int (*close_session)(void *ctx, void *session);
    int (*remove_session)(void *ctx, void *session);
    int (*decrypt)(void *ctx, void *session, const uint8_t *kid, size_t kid_len,
                   const uint8_t *iv, size_t iv_len, uint32_t scheme,
                   uint32_t crypt_byte_block, uint32_t skip_byte_block,
                   const uint8_t *in, uint8_t *out, size_t len,
                   const IllcaDrmSubsample *subsamples, size_t subsample_count);
    int (*key_status)(void *ctx, void *session, const uint8_t *kid, size_t kid_len,
                      int *status_out, uint64_t *expires_out);
    int (*load_session)(void *ctx, const char *key_system, const char *session_id,
                        void **session_out, uint8_t *message_out, size_t message_cap,
                        size_t *message_len, int *message_type);
    int (*poll_message)(void *ctx, void *session, uint8_t *message_out, size_t message_cap,
                        size_t *message_len, int *message_type);
    int (*session_id)(void *ctx, void *session, char *out, size_t out_cap, size_t *out_len);
    int (*distinctive_id)(void *ctx, uint8_t out[16]);
};

typedef struct {
    int route;
    int advertise;
    int max_robustness;
    uint32_t schemes;
    uint32_t session_types;
    int security_level;
    int decrypt_mode;
    char reason[96];
    uint32_t init_data_types;
    int persistent;
    int distinctive_id;
    int can_load_session;
    int fallback_route;
    int hdcp_max;
} IllcaDrmRoute;

typedef struct {
    int plan;
    int can_read_plaintext;
    int requires_secure_decoder;
} IllcaDrmDecryptPlan;

int if_drm_decrypt_plan(const IllcaDrmRoute *route, uint32_t scheme,
                              IllcaDrmDecryptPlan *out);

int if_drm_route(const char *key_system, IllcaDrmPlatformHost *platform_or_null,
                       int allow_wrapped_chinadrm, IllcaDrmRoute *out);

typedef struct {
    const char *os_name;
    const char *mechanism;
    const char *keystore;
    const char *widevine_uuid;
    int widevine_via_host;
    int playready_via_host;
    int fairplay_via_host;
    int chinadrm_via_host;
    const char *keystore_alias;
    const char *keystore_wrap;
    const char *keystore_sign;
    int keystore_via_host;
} IllcaDrmPlatformDescriptor;

const IllcaDrmPlatformDescriptor *if_drm_platform_descriptor(void);

typedef struct IllcaDrmEme IllcaDrmEme;

IllcaDrmEme *if_drm_eme_open(const char *key_system,
                                      IllcaDrmPlatformHost *platform_or_null,
                                      IllcaDrmDevice *device_or_null,
                                      const IllcaDrmHost *host_or_null,
                                      int allow_wrapped_chinadrm,
                                      uint64_t now_unix_seconds,
                                      uint32_t session_type, int init_data_type,
                                      const uint8_t *init_data, size_t init_data_len,
                                      uint8_t *message_out, size_t message_cap,
                                      size_t *message_len, int *message_type,
                                      IllcaDrmRoute *route_out, int *error_out);
int if_drm_eme_route(const IllcaDrmEme *eme);
const char *if_drm_eme_session_id(const IllcaDrmEme *eme);
uint32_t if_drm_eme_session_type(const IllcaDrmEme *eme);
void if_drm_eme_set_time(IllcaDrmEme *eme, uint64_t now_unix_seconds);
int if_drm_eme_set_verify_options(IllcaDrmEme *eme,
                                        const IllcaDrmVerifyOptions *options);
int if_drm_eme_update(IllcaDrmEme *eme, const uint8_t *response, size_t response_len);
int if_drm_eme_close(IllcaDrmEme *eme);
int if_drm_eme_remove(IllcaDrmEme *eme);
int if_drm_eme_decrypt(IllcaDrmEme *eme, const uint8_t *kid, size_t kid_len,
                             const uint8_t *iv, size_t iv_len, uint32_t scheme,
                             uint32_t crypt_byte_block, uint32_t skip_byte_block,
                             const uint8_t *in, uint8_t *out, size_t len,
                             const IllcaDrmSubsample *subsamples, size_t subsample_count);
int if_drm_eme_key_status(IllcaDrmEme *eme, const uint8_t *kid, size_t kid_len,
                                int *status_out, uint64_t *expires_out);
void if_drm_eme_destroy(IllcaDrmEme *eme);

typedef struct {
    const IllcaDrmCreateOptions *create;
    const IllcaDrmStorage *storage;
    const IllcaDrmIssuerKey *issuers;
    size_t issuer_count;
    uint32_t min_key_epoch;
    const IllcaDrmIssuerKeyV3 *issuers_v3;
    size_t issuer_v3_count;
} IllcaDrmEmeOptions;

IllcaDrmEme *if_drm_eme_open_ex(const char *key_system,
                                         IllcaDrmPlatformHost *platform_or_null,
                                         IllcaDrmDevice *device_or_null,
                                         const IllcaDrmHost *host_or_null,
                                         const IllcaDrmEmeOptions *options_or_null,
                                         int allow_wrapped_chinadrm,
                                         uint64_t now_unix_seconds,
                                         uint32_t session_type, int init_data_type,
                                         const uint8_t *init_data, size_t init_data_len,
                                         uint8_t *message_out, size_t message_cap,
                                         size_t *message_len, int *message_type,
                                         IllcaDrmRoute *route_out, int *error_out);
IllcaDrmEme *if_drm_eme_load(const char *key_system,
                                      IllcaDrmPlatformHost *platform_or_null,
                                      IllcaDrmDevice *device_or_null,
                                      const IllcaDrmHost *host_or_null,
                                      const IllcaDrmStorage *storage_or_null,
                                      int allow_wrapped_chinadrm,
                                      uint64_t now_unix_seconds,
                                      const char *session_id,
                                      uint8_t *message_out, size_t message_cap,
                                      size_t *message_len, int *message_type,
                                      IllcaDrmRoute *route_out, int *error_out);
int if_drm_eme_set_storage(IllcaDrmEme *eme, const IllcaDrmStorage *storage_or_null);
int if_drm_eme_set_issuers(IllcaDrmEme *eme, const IllcaDrmIssuerKey *issuers,
                                 size_t issuer_count, uint32_t min_key_epoch);
int if_drm_eme_set_issuers_v3(IllcaDrmEme *eme, const IllcaDrmIssuerKeyV3 *issuers,
                                    size_t issuer_count, uint32_t min_key_epoch);
int if_drm_eme_apply_trust_list(IllcaDrmEme *eme, int root_sig_alg,
                                      const uint8_t *root_public_key, size_t root_public_key_len,
                                      const uint8_t *blob, size_t blob_len, uint64_t now,
                                      uint64_t min_generation, IllcaDrmTrustListInfo *info_out);
IllcaDrmEme *if_drm_eme_load_ex(const char *key_system,
                                         IllcaDrmPlatformHost *platform_or_null,
                                         IllcaDrmDevice *device_or_null,
                                         const IllcaDrmHost *host_or_null,
                                         const IllcaDrmStorage *storage_or_null,
                                         const IllcaDrmEmeOptions *options_or_null,
                                         int allow_wrapped_chinadrm,
                                         uint64_t now_unix_seconds,
                                         const char *session_id,
                                         uint8_t *message_out, size_t message_cap,
                                         size_t *message_len, int *message_type,
                                         IllcaDrmRoute *route_out, int *error_out);
int if_drm_eme_session_keys(IllcaDrmEme *eme, IllcaDrmKeyStatusEntry *entries,
                                  size_t entry_cap, size_t *entry_count);
int if_drm_eme_flush(IllcaDrmEme *eme);
int if_drm_eme_distinctive_id(IllcaDrmEme *eme, uint8_t out[16]);
int if_drm_eme_remove_ex(IllcaDrmEme *eme, uint8_t *message_out, size_t message_cap,
                               size_t *message_len, int *message_type);

#ifdef __cplusplus
}
#endif
#endif
