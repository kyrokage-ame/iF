#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>
#include "if_drm.h"

static int checks = 0;
static int failures = 0;
#define CHECK(cond) do { checks++; if (!(cond)) { failures++; printf("FAIL %s:%d %s\n", __FILE__, __LINE__, #cond); } } while (0)

static int hexval(char ch) {
    if (ch >= '0' && ch <= '9') return ch - '0';
    if (ch >= 'a' && ch <= 'f') return ch - 'a' + 10;
    if (ch >= 'A' && ch <= 'F') return ch - 'A' + 10;
    return -1;
}
static size_t unhex(const char *s, uint8_t *out) {
    size_t n = strlen(s) / 2;
    for (size_t i = 0; i < n; i++) out[i] = (uint8_t)(hexval(s[2 * i]) * 16 + hexval(s[2 * i + 1]));
    return n;
}

static const uint8_t KEK[16] = {0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15};
static const uint8_t ISSUER[32] = {0x10,0x11,0x12,0x13,0x14,0x15,0x16,0x17,0x18,0x19,0x1a,0x1b,0x1c,0x1d,0x1e,0x1f,
                                   0x20,0x21,0x22,0x23,0x24,0x25,0x26,0x27,0x28,0x29,0x2a,0x2b,0x2c,0x2d,0x2e,0x2f};
static const uint8_t DEVICE_ID[16] = {0xd0,0xd1,0xd2,0xd3,0xd4,0xd5,0xd6,0xd7,0xd8,0xd9,0xda,0xdb,0xdc,0xdd,0xde,0xdf};
static const uint8_t KID[16] = {0x00,0x11,0x22,0x33,0x44,0x55,0x66,0x77,0x88,0x99,0xaa,0xbb,0xcc,0xdd,0xee,0xff};
static const uint8_t CONTENT_KEY[16] = {0x2b,0x7e,0x15,0x16,0x28,0xae,0xd2,0xa6,0xab,0xf7,0x15,0x88,0x09,0xcf,0x4f,0x3c};

/* Test-only issuer keys generated with OpenSSL for ADL3 verification. */
static const uint8_t RSA_TEST_N[256] = {
    0xe7, 0xa9, 0x80, 0xd7, 0x43, 0xa8, 0xd4, 0xfa, 0x6c, 0xc8, 0xf2, 0x28,
    0x0d, 0x8a, 0xa7, 0x82, 0x42, 0xcc, 0x09, 0xc7, 0xa7, 0xcc, 0x1f, 0x4d,
    0xca, 0x19, 0x60, 0x52, 0x5b, 0x69, 0x0e, 0x69, 0x3a, 0xde, 0xd0, 0xb4,
    0xf5, 0x2c, 0x74, 0x9c, 0x0b, 0xed, 0xc0, 0xfe, 0xec, 0x7c, 0xb6, 0x21,
    0xd2, 0x4e, 0x50, 0x87, 0x4d, 0x1f, 0x06, 0x3c, 0x68, 0x05, 0x4d, 0xcf,
    0x9b, 0x17, 0x68, 0x31, 0x76, 0x0d, 0x2e, 0x0b, 0xc9, 0xbd, 0x4a, 0x87,
    0x94, 0xc7, 0x69, 0x39, 0xbf, 0x64, 0xc2, 0xc9, 0x1f, 0x11, 0xb6, 0x1f,
    0x76, 0x87, 0xb8, 0x35, 0x3c, 0x8a, 0x20, 0xa8, 0x39, 0xd9, 0xc7, 0x80,
    0x96, 0x04, 0xd3, 0x06, 0x12, 0xb2, 0x7e, 0xf9, 0x1d, 0xa2, 0xfe, 0xa2,
    0x26, 0xc3, 0x58, 0xa3, 0x25, 0x61, 0x39, 0x01, 0xa5, 0x47, 0xb8, 0x2f,
    0xc3, 0x0a, 0xc0, 0x71, 0x45, 0x33, 0x7c, 0x30, 0xb6, 0x64, 0x13, 0x34,
    0xa9, 0xe3, 0x2c, 0x99, 0x2a, 0x7c, 0x3b, 0xda, 0xb0, 0x3d, 0x90, 0xd7,
    0x5c, 0xaa, 0x4a, 0x7a, 0xe2, 0x08, 0x25, 0xb6, 0x3e, 0xc0, 0x31, 0x5a,
    0x1f, 0x0e, 0xde, 0x1b, 0xbc, 0x16, 0x14, 0x55, 0x55, 0x3b, 0x5a, 0x8a,
    0x34, 0x99, 0x70, 0x2a, 0x76, 0xf9, 0x9a, 0xa0, 0x45, 0x17, 0xb8, 0xc2,
    0x3c, 0x9a, 0xc8, 0xfe, 0x30, 0x8f, 0xcc, 0x77, 0x64, 0x51, 0xda, 0x7c,
    0x66, 0x9d, 0xa3, 0x56, 0x67, 0x78, 0x3d, 0x16, 0x16, 0x3a, 0x1a, 0xaf,
    0x6a, 0x58, 0x38, 0x6f, 0xda, 0xd6, 0x48, 0x56, 0xfc, 0xe2, 0x06, 0xc9,
    0x64, 0x8c, 0x7c, 0x2a, 0x08, 0xb3, 0x9b, 0x4d, 0x8e, 0xf4, 0xde, 0xf2,
    0x4b, 0xdb, 0xe0, 0x60, 0x0b, 0xb1, 0xa7, 0x50, 0xcf, 0xe0, 0xbc, 0x36,
    0xbc, 0x63, 0x04, 0x07, 0x04, 0xcd, 0x30, 0x5c, 0xcf, 0xcc, 0x99, 0xfb,
    0x14, 0xa6, 0xe0, 0x8f,
};
static const uint8_t RSA_TEST_D[256] = {
    0x0c, 0xd6, 0xea, 0x2d, 0x71, 0xd6, 0xd5, 0xf0, 0x2c, 0x63, 0x55, 0x9d,
    0x1a, 0x1c, 0x2d, 0x7d, 0x1c, 0xbb, 0xc9, 0xb6, 0xf9, 0xb0, 0xfa, 0xce,
    0x9b, 0x7d, 0x2f, 0x6c, 0x0e, 0xd3, 0x36, 0xeb, 0xd4, 0x6e, 0x9a, 0x26,
    0xa8, 0xd1, 0x28, 0x84, 0x3a, 0x23, 0xe1, 0xd4, 0x76, 0x0a, 0xf6, 0xde,
    0x61, 0x95, 0x48, 0x73, 0x05, 0x00, 0xa6, 0xe7, 0x8a, 0xbf, 0xcb, 0xef,
    0x60, 0x46, 0x95, 0xd6, 0x57, 0xf2, 0xa4, 0xc5, 0x41, 0xea, 0x00, 0xb8,
    0xe5, 0xd8, 0x11, 0xce, 0xef, 0x8c, 0xf5, 0xd2, 0x34, 0xf4, 0x9f, 0x33,
    0xbc, 0x5b, 0x78, 0xbe, 0x78, 0x52, 0x80, 0xa8, 0xdb, 0x60, 0x89, 0x2e,
    0x69, 0x46, 0xb8, 0x51, 0x20, 0xfe, 0x71, 0xe7, 0x20, 0xb4, 0x84, 0xd2,
    0x17, 0x4f, 0xe7, 0x3c, 0xe1, 0x4a, 0xea, 0x72, 0xc8, 0x9d, 0x74, 0xb3,
    0x0a, 0x1e, 0x56, 0x25, 0xde, 0xb7, 0x24, 0x12, 0x8e, 0x5e, 0x0a, 0x59,
    0xf6, 0xdc, 0xb1, 0x1c, 0xad, 0x0b, 0xbd, 0x93, 0x1e, 0x4d, 0xf7, 0xcf,
    0x3d, 0xc2, 0xfd, 0x82, 0xb0, 0x69, 0x61, 0x30, 0x6b, 0xf8, 0x9d, 0x1f,
    0x7c, 0xa3, 0xa0, 0x81, 0x52, 0x78, 0xd3, 0xc6, 0xe8, 0x00, 0xbb, 0xe1,
    0xa9, 0xa5, 0x32, 0x0e, 0xd4, 0x27, 0x7d, 0x1a, 0xab, 0x99, 0x79, 0xb7,
    0xa3, 0xf4, 0x90, 0x88, 0xa6, 0x32, 0x26, 0x6e, 0x9a, 0xd5, 0x45, 0xef,
    0x81, 0x45, 0x6b, 0x1a, 0xe9, 0x01, 0xe9, 0x50, 0x67, 0x36, 0xe6, 0xf6,
    0x92, 0xf9, 0xfc, 0xc0, 0xc4, 0xfb, 0xb2, 0xd1, 0x0a, 0xb8, 0xba, 0x87,
    0xf5, 0x86, 0x5e, 0x70, 0x5a, 0x48, 0xfd, 0xae, 0xb4, 0xc1, 0xf0, 0x20,
    0x3c, 0xf7, 0xa2, 0xa7, 0xbf, 0xd5, 0x1c, 0x73, 0xb5, 0x01, 0x03, 0x68,
    0xb2, 0xd4, 0x3d, 0x0b, 0xeb, 0x75, 0x3f, 0xdc, 0x22, 0x9b, 0x91, 0x94,
    0x51, 0x16, 0x61, 0x91,
};
static const uint8_t EC_TEST_PRIV[32] = {
    0xf2, 0x18, 0xfc, 0x9c, 0x2e, 0x2d, 0xcd, 0x0a, 0x44, 0x9f, 0x59, 0xdf,
    0xca, 0xc5, 0x44, 0x14, 0x5a, 0xa2, 0x9d, 0x0c, 0x9f, 0x2b, 0x5f, 0xe2,
    0xfd, 0xa7, 0xea, 0x56, 0xc4, 0x1b, 0x93, 0x57,
};
static const uint8_t EC_TEST_PUB[65] = {
    0x04, 0x86, 0x21, 0xdb, 0x82, 0xfa, 0x75, 0x23, 0x75, 0xc5, 0xf1, 0x44,
    0x5f, 0xff, 0x83, 0xfb, 0x0b, 0x97, 0x61, 0x1d, 0x55, 0xa0, 0xed, 0x56,
    0x76, 0x99, 0xca, 0xe5, 0xb9, 0x2e, 0xee, 0xb7, 0xc5, 0x5f, 0xa7, 0x6a,
    0x71, 0xa2, 0xe3, 0x5b, 0xae, 0x37, 0xb7, 0x6e, 0x96, 0x97, 0x2a, 0xe1,
    0xa8, 0x8c, 0x97, 0x8b, 0x6b, 0x72, 0x57, 0x86, 0xca, 0x36, 0x41, 0xbb,
    0x97, 0x6a, 0xf1, 0xc1, 0x55,
};

static IllcaDrmLicenseInfo base_info(void) {
    IllcaDrmLicenseInfo info;
    memset(&info, 0, sizeof(info));
    memcpy(info.kid, KID, 16);
    memset(info.license_id, 0x51, 16);
    memset(info.issuer_id, 0x52, 16);
    memcpy(info.device_id, DEVICE_ID, 16);
    info.not_before = 1000;
    info.expires = 2000;
    info.policy_flags = IF_DRM_POLICY_PERSISTENT | IF_DRM_POLICY_OFFLINE;
    info.max_width = 1920;
    info.max_height = 1080;
    info.scheme = IF_DRM_SCHEME_CENC;
    return info;
}
static IllcaDrmVerifyOptions base_opts(void) {
    IllcaDrmVerifyOptions opts;
    memset(&opts, 0, sizeof(opts));
    opts.now = 1500;
    opts.width = 1280;
    opts.height = 720;
    return opts;
}

static int mock_probe(void *ctx, const char *key_system, IllcaDrmPlatformCaps *caps) {
    (void)ctx;
    memset(caps, 0, sizeof(*caps));
    if (strcmp(key_system, "com.widevine.alpha") == 0 || strcmp(key_system, "com.huawei.wiseplay") == 0) {
        caps->present = 1;
        caps->schemes = IF_DRM_SCHEME_CENC | IF_DRM_SCHEME_CBCS;
        caps->session_types = IF_DRM_SESSION_TEMPORARY | IF_DRM_SESSION_PERSISTENT_LICENSE;
        caps->max_robustness = IF_DRM_ROBUSTNESS_HW_ALL;
        caps->security_level = IF_DRM_ROBUSTNESS_HW_ALL;
        strcpy(caps->security_level_name, "L1");
        caps->hdcp_max = 22;
        caps->persistent = 1;
        caps->distinctive_id = 1;
        caps->decrypt_mode = IF_DRM_DECRYPT_SECURE_DECODE_ONLY;
        return IF_OK;
    }
    return IF_OK;
}
static int mock_open(void *ctx, const char *key_system, uint32_t session_type, int init_data_type,
                     const uint8_t *init_data, size_t init_data_len, void **session_out,
                     uint8_t *message_out, size_t message_cap, size_t *message_len, int *message_type) {
    int *fail = (int *)ctx;
    (void)key_system; (void)session_type; (void)init_data_type; (void)init_data; (void)init_data_len;
    if (fail && *fail) return IF_ERR_UNSUPPORTED;
    if (message_cap < 4) return IF_DRM_ERR_BUFFER;
    memcpy(message_out, "MOCK", 4);
    *message_len = 4;
    *message_type = IF_DRM_MSG_LICENSE_REQUEST;
    *session_out = (void *)0x1234;
    return IF_OK;
}
static int mock_update(void *ctx, void *session, const uint8_t *response, size_t response_len) {
    (void)ctx; (void)response; (void)response_len;
    return session == (void *)0x1234 ? IF_OK : IF_ERR_INVALID;
}
static int mock_close(void *ctx, void *session) {
    (void)ctx;
    return session == (void *)0x1234 ? IF_OK : IF_ERR_INVALID;
}
static int mock_decrypt(void *ctx, void *session, const uint8_t *kid, size_t kid_len,
                        const uint8_t *iv, size_t iv_len, uint32_t scheme,
                        uint32_t crypt_byte_block, uint32_t skip_byte_block,
                        const uint8_t *in, uint8_t *out, size_t len,
                        const IllcaDrmSubsample *subsamples, size_t subsample_count) {
    (void)ctx; (void)kid; (void)kid_len; (void)iv; (void)iv_len; (void)scheme;
    (void)crypt_byte_block; (void)skip_byte_block; (void)subsamples; (void)subsample_count; (void)in; (void)out; (void)len;
    if (session != (void *)0x1234) return IF_ERR_INVALID;
    return IF_ERR_UNSUPPORTED;
}
static int mock_status(void *ctx, void *session, const uint8_t *kid, size_t kid_len,
                       int *status_out, uint64_t *expires_out) {
    (void)ctx; (void)kid; (void)kid_len;
    if (session != (void *)0x1234) return IF_ERR_INVALID;
    *status_out = IF_DRM_KEY_USABLE;
    *expires_out = 0;
    return IF_OK;
}

static int host_messages = 0;
static int host_keys = 0;
static void on_msg(void *ctx, const char *session_id, int message_type, const uint8_t *message, size_t message_len) {
    (void)ctx; (void)session_id; (void)message_type; (void)message; (void)message_len;
    host_messages++;
}
static void on_keys(void *ctx, const char *session_id, const uint8_t *kid, size_t kid_len, int key_status) {
    (void)ctx; (void)session_id; (void)kid; (void)kid_len; (void)key_status;
    host_keys++;
}

static int x_host_messages = 0;
static void x_on_msg(void *ctx, const char *sid, int type, const uint8_t *msg, size_t len) {
    (void)ctx; (void)sid; (void)type; (void)msg; (void)len;
    x_host_messages++;
}

typedef struct {
    int open_mode;
    int poll_index;
    int update_rc;
} XMock;

static int xmock_probe(void *ctx, const char *ks, IllcaDrmPlatformCaps *caps) {
    (void)ctx;
    memset(caps, 0, sizeof(*caps));
    if (strcmp(ks, "com.widevine.alpha") == 0 || strcmp(ks, "com.huawei.wiseplay") == 0 ||
        strcmp(ks, "com.wiseplay.drm") == 0) {
        caps->present = 1;
        caps->schemes = IF_DRM_SCHEME_CENC;
        caps->session_types = IF_DRM_SESSION_TEMPORARY | IF_DRM_SESSION_PERSISTENT_LICENSE;
        caps->max_robustness = IF_DRM_ROBUSTNESS_HW_ALL;
        caps->security_level = 3;
        caps->hdcp_max = 22;
        caps->persistent = 0;
        caps->distinctive_id = 1;
        caps->decrypt_mode = IF_DRM_DECRYPT_RAW;
    }
    return IF_OK;
}
static int xmock_open(void *ctx, const char *ks, uint32_t st, int idt, const uint8_t *init, size_t init_len,
                     void **session_out, uint8_t *msg, size_t cap, size_t *len, int *type) {
    XMock *m = (XMock *)ctx;
    (void)ks; (void)st; (void)idt; (void)init; (void)init_len;
    if (m->open_mode == 1) { *len = 4096; return IF_DRM_ERR_BUFFER; }
    if (m->open_mode == 2) return IF_ERR_UNSUPPORTED;
    if (cap < 4) return IF_DRM_ERR_BUFFER;
    memcpy(msg, "MOCK", 4);
    *len = 4;
    *type = 99;
    *session_out = (void *)0x1234;
    return IF_OK;
}
static int xmock_update(void *ctx, void *session, const uint8_t *resp, size_t len) {
    XMock *m = (XMock *)ctx;
    (void)session; (void)resp; (void)len;
    return m->update_rc;
}
static int xmock_close(void *ctx, void *session) { (void)ctx; (void)session; return IF_OK; }
static int xmock_decrypt(void *ctx, void *session, const uint8_t *kid, size_t kid_len, const uint8_t *iv,
                        size_t iv_len, uint32_t scheme, uint32_t cbb, uint32_t sbb, const uint8_t *in,
                        uint8_t *out, size_t len, const IllcaDrmSubsample *subs, size_t sub_count) {
    (void)ctx; (void)session; (void)kid; (void)kid_len; (void)iv; (void)iv_len; (void)scheme;
    (void)cbb; (void)sbb; (void)in; (void)out; (void)len; (void)subs; (void)sub_count;
    return IF_ERR_UNSUPPORTED;
}
static int xmock_distinctive(void *ctx, uint8_t out[16]) {
    (void)ctx;
    memset(out, 0x5a, 16);
    return IF_OK;
}
static int xmock_poll(void *ctx, void *session, uint8_t *msg, size_t cap, size_t *len, int *type) {
    XMock *m = (XMock *)ctx;
    (void)session;
    if (m->poll_index >= 2) return IF_ERR_NOT_FOUND;
    if (cap < 5) { *len = 5; return IF_DRM_ERR_BUFFER; }
    memcpy(msg, m->poll_index == 0 ? "REL-1" : "REL-2", 5);
    *len = 5;
    *type = IF_DRM_MSG_LICENSE_RELEASE;
    m->poll_index++;
    return IF_OK;
}

static void x_make_pssh(const char *ks_name, uint8_t *pssh, size_t *pssh_len) {
    const IllcaDrmKeySystem *ks = if_drm_key_system_find(ks_name);
    memset(pssh, 0, 56);
    *pssh_len = 56;
    pssh[3] = 56;
    memcpy(pssh + 4, "pssh", 4);
    pssh[8] = 1;
    memcpy(pssh + 12, ks->system_id, 16);
    pssh[31] = 1;
    memcpy(pssh + 32, KID, 16);
    pssh[51] = 4;
    memcpy(pssh + 52, "data", 4);
}

static void extra_route_tests(void) {
    IllcaDrmSoftwareDevice sw;
    IllcaDrmDevice device;
    if_drm_software_device_init(&sw, KEK, ISSUER, DEVICE_ID, &device);
    IllcaDrmLicenseInfo info;
    memset(&info, 0, sizeof(info));
    memcpy(info.kid, KID, 16);
    memset(info.license_id, 0x51, 16);
    memset(info.issuer_id, 0x52, 16);
    memcpy(info.device_id, DEVICE_ID, 16);
    info.not_before = 1000;
    info.expires = 2000;
    info.policy_flags = IF_DRM_POLICY_PERSISTENT | IF_DRM_POLICY_OFFLINE;
    info.scheme = IF_DRM_SCHEME_CENC;
    uint8_t license[IF_DRM_LICENSE_LEN];
    CHECK(if_drm_license_issue(&device, &info, CONTENT_KEY, license) == IF_OK);

    XMock mock;
    memset(&mock, 0, sizeof(mock));
    IllcaDrmPlatformHost platform;
    memset(&platform, 0, sizeof(platform));
    platform.ctx = &mock;
    platform.probe = xmock_probe;
    platform.open_session = xmock_open;
    platform.update_session = xmock_update;
    platform.close_session = xmock_close;
    platform.remove_session = xmock_close;
    platform.poll_message = xmock_poll;

    IllcaDrmRoute route;
    CHECK(if_drm_route("com.huawei.wiseplay", &platform, 1, &route) == IF_OK);
    CHECK(route.route == IF_DRM_ROUTE_PLATFORM && route.fallback_route == IF_DRM_ROUTE_CORE);
    CHECK(route.hdcp_max == 22 && route.max_robustness == 1);
    CHECK(route.persistent == 0 && route.session_types == IF_DRM_SESSION_TEMPORARY);
    CHECK(route.can_load_session == 0 && route.distinctive_id == 0);
    CHECK(route.decrypt_mode == IF_DRM_DECRYPT_SECURE_DECODE_ONLY);
    CHECK(if_drm_route("com.huawei.wiseplay", &platform, 0, &route) == IF_OK);
    CHECK(route.fallback_route == IF_DRM_ROUTE_NONE);

    platform.decrypt = xmock_decrypt;
    platform.distinctive_id = xmock_distinctive;
    CHECK(if_drm_route("com.widevine.alpha", &platform, 0, &route) == IF_OK);
    CHECK(route.decrypt_mode == IF_DRM_DECRYPT_RAW && route.distinctive_id == 1);
    CHECK(route.session_types == IF_DRM_SESSION_TEMPORARY && route.persistent == 0);

    IllcaDrmPlatformHost broken = platform;
    broken.update_session = NULL;
    CHECK(if_drm_route("com.widevine.alpha", &broken, 0, &route) == IF_OK);
    CHECK(route.route == IF_DRM_ROUTE_NONE && route.advertise == 0);
    CHECK(if_drm_route("com.huawei.wiseplay", &broken, 1, &route) == IF_OK);
    CHECK(route.route == IF_DRM_ROUTE_CORE && route.advertise == 1 && route.fallback_route == IF_DRM_ROUTE_NONE);

    uint8_t pssh[56];
    size_t pssh_len;
    uint8_t message[1024];
    size_t message_len = 0;
    int message_type = -1;
    int eme_error = -1;
    IllcaDrmHost host;
    memset(&host, 0, sizeof(host));
    host.on_session_message = x_on_msg;

    x_make_pssh("com.widevine.alpha", pssh, &pssh_len);
    x_host_messages = 0;
    IllcaDrmEme *eme = if_drm_eme_open("com.widevine.alpha", &platform, NULL, &host, 0, 1500,
                                                IF_DRM_SESSION_TEMPORARY, IF_DRM_INIT_CENC,
                                                pssh, pssh_len, message, sizeof(message),
                                                &message_len, &message_type, &route, &eme_error);
    CHECK(eme != NULL && eme_error == IF_OK);
    CHECK(message_len == 4 && message_type == IF_DRM_MSG_LICENSE_REQUEST);
    CHECK(x_host_messages == 1);
    CHECK(if_drm_eme_session_type(eme) == IF_DRM_SESSION_TEMPORARY);
    mock.update_rc = IF_ERR_UNSUPPORTED;
    mock.poll_index = 0;
    x_host_messages = 0;
    CHECK(if_drm_eme_update(eme, (const uint8_t *)"x", 1) == IF_ERR_UNSUPPORTED);
    CHECK(x_host_messages == 2);
    mock.update_rc = IF_OK;
    mock.poll_index = 0;
    CHECK(if_drm_eme_remove_ex(eme, message, sizeof(message), &message_len, &message_type) == IF_OK);
    CHECK(message_len == 5 && memcmp(message, "REL-1", 5) == 0);
    CHECK(if_drm_eme_remove_ex(eme, message, sizeof(message), &message_len, &message_type) == IF_OK);
    CHECK(message_len == 5 && memcmp(message, "REL-2", 5) == 0);
    CHECK(if_drm_eme_remove_ex(eme, message, sizeof(message), &message_len, &message_type) == IF_OK);
    CHECK(message_len == 0);
    if_drm_eme_destroy(eme);

    x_make_pssh("com.huawei.wiseplay", pssh, &pssh_len);
    mock.open_mode = 1;
    eme = if_drm_eme_open("com.huawei.wiseplay", &platform, &device, NULL, 1, 1500,
                                IF_DRM_SESSION_TEMPORARY, IF_DRM_INIT_CENC,
                                pssh, pssh_len, message, sizeof(message),
                                &message_len, &message_type, &route, &eme_error);
    CHECK(eme == NULL && eme_error == IF_DRM_ERR_BUFFER && message_len == 4096);
    CHECK(route.route == IF_DRM_ROUTE_PLATFORM);

    mock.open_mode = 2;
    eme = if_drm_eme_open("com.huawei.wiseplay", &platform, &device, NULL, 1, 1500,
                                IF_DRM_SESSION_TEMPORARY, IF_DRM_INIT_CENC,
                                pssh, pssh_len, message, sizeof(message),
                                &message_len, &message_type, &route, &eme_error);
    CHECK(eme != NULL && if_drm_eme_route(eme) == IF_DRM_ROUTE_CORE);
    CHECK(route.route == IF_DRM_ROUTE_CORE && route.fallback_route == IF_DRM_ROUTE_NONE);
    CHECK(route.schemes == (IF_DRM_SCHEME_CENC | IF_DRM_SCHEME_CBCS));
    CHECK((route.session_types & IF_DRM_SESSION_PERSISTENT_LICENSE) != 0);
    CHECK(route.persistent == 1 && route.can_load_session == 1 && route.hdcp_max == 0);
    IllcaDrmDecryptPlan plan;
    CHECK(if_drm_decrypt_plan(&route, IF_DRM_SCHEME_CBCS, &plan) == IF_OK);
    CHECK(plan.plan == IF_DRM_PLAN_RAW_CORE && plan.can_read_plaintext == 1);
    if_drm_eme_destroy(eme);
    mock.open_mode = 0;

    x_make_pssh("app.kyrokageame.illca.drm", pssh, &pssh_len);
    eme = if_drm_eme_open("app.kyrokageame.illca.drm", NULL, NULL, NULL, 0, 1500,
                                IF_DRM_SESSION_TEMPORARY, IF_DRM_INIT_CENC,
                                pssh, pssh_len, message, sizeof(message),
                                &message_len, &message_type, &route, &eme_error);
    CHECK(eme == NULL && eme_error == IF_DRM_ERR_DEVICE);

    char x_base[128], x_dir[160], x_deep[192], x_cmd[320];
    snprintf(x_base, sizeof(x_base), "/tmp/illca-drm-test-%d", (int)getpid());
    snprintf(x_dir, sizeof(x_dir), "%s/drm", x_base);
    snprintf(x_deep, sizeof(x_deep), "%s/drm/nope/deep", x_base);
    snprintf(x_cmd, sizeof(x_cmd), "rm -rf %s && mkdir -p %s", x_base, x_base);
    (void)system(x_cmd);
    IllcaDrmFileStorage fs;
    IllcaDrmStorage storage;
    CHECK(if_drm_file_storage_init(&fs, x_dir, &storage) == IF_OK);
    struct stat st;
    CHECK(stat(x_dir, &st) == 0 && (st.st_mode & 0777) == 0700);
    CHECK(if_drm_file_storage_init(&fs, x_deep, &storage) == IF_DRM_ERR_STORAGE);
    CHECK(if_drm_file_storage_init(&fs, x_dir, &storage) == IF_OK);

    IllcaDrmEmeOptions eopts;
    memset(&eopts, 0, sizeof(eopts));
    eopts.storage = &storage;
    eme = if_drm_eme_open_ex("app.kyrokageame.illca.drm", NULL, &device, NULL, &eopts, 0, 1500,
                                   IF_DRM_SESSION_PERSISTENT_USAGE_RECORD, IF_DRM_INIT_CENC,
                                   pssh, pssh_len, message, sizeof(message),
                                   &message_len, &message_type, &route, &eme_error);
    CHECK(eme != NULL && eme_error == IF_OK);
    char sid[128];
    snprintf(sid, sizeof(sid), "%s", if_drm_eme_session_id(eme));
    CHECK(if_drm_eme_update(eme, license, sizeof(license)) == IF_OK);
    uint8_t iv8[8] = {1,2,3,4,5,6,7,8};
    uint8_t ct[32], out[32], pt[32];
    for (int i = 0; i < 32; i++) pt[i] = (uint8_t)(i + 1);
    CHECK(if_drm_cenc_crypt(CONTENT_KEY, iv8, 8, pt, ct, 32, NULL, 0) == IF_OK);
    CHECK(if_drm_eme_decrypt(eme, KID, 16, iv8, 8, IF_DRM_SCHEME_CENC, 0, 0, ct, out, 32, NULL, 0) == IF_OK);
    CHECK(memcmp(out, pt, 32) == 0);
    CHECK(if_drm_eme_close(eme) == IF_OK);
    IllcaDrmKeyStatusEntry entries[16];
    size_t entry_count = 99;
    CHECK(if_drm_eme_session_keys(eme, entries, 16, &entry_count) == IF_OK && entry_count == 0);
    if_drm_eme_destroy(eme);

    eme = if_drm_eme_load("app.kyrokageame.illca.drm", NULL, &device, NULL, &storage, 0, 1500,
                                sid, message, sizeof(message), &message_len, &message_type, &route, &eme_error);
    CHECK(eme != NULL && eme_error == IF_OK);
    CHECK(if_drm_eme_session_type(eme) == IF_DRM_SESSION_PERSISTENT_USAGE_RECORD);
    CHECK(message_len == 0);
    CHECK(if_drm_eme_remove_ex(eme, message, sizeof(message), &message_len, &message_type) == IF_OK);
    CHECK(message_len > 4 && memcmp(message, "ADU1", 4) == 0 && message_type == IF_DRM_MSG_LICENSE_RELEASE);
    if_drm_eme_destroy(eme);

    eme = if_drm_eme_load("org.w3.clearkey", NULL, NULL, NULL, &storage, 0, 1500,
                                sid, message, sizeof(message), &message_len, &message_type, &route, &eme_error);
    CHECK(eme == NULL && eme_error == IF_ERR_UNSUPPORTED);

    IllcaDrmCore *core = if_drm_core_new("app.kyrokageame.illca.drm", NULL, &device, 1500);
    CHECK(core != NULL);
    char csid[IF_DRM_SESSION_ID_LEN];
    CHECK(if_drm_core_create_session(core, IF_DRM_SESSION_TEMPORARY, IF_DRM_INIT_CENC,
                                           pssh, pssh_len, csid, sizeof(csid), message, sizeof(message),
                                           &message_len, &message_type) == IF_OK);
    uint32_t stype = 0;
    CHECK(if_drm_core_session_type(core, csid, &stype) == IF_OK && stype == IF_DRM_SESSION_TEMPORARY);
    uint8_t twice[IF_DRM_LICENSE_LEN * 2];
    memcpy(twice, license, sizeof(license));
    memcpy(twice + sizeof(license), license, sizeof(license));
    CHECK(if_drm_core_update_session(core, csid, twice, sizeof(twice)) == IF_OK);
    entry_count = 0;
    CHECK(if_drm_core_session_keys(core, csid, entries, 16, &entry_count) == IF_OK && entry_count == 1);
    CHECK(if_drm_core_wipe_session_keys(core, csid) == IF_OK);
    CHECK(if_drm_core_session_keys(core, csid, entries, 16, &entry_count) == IF_OK);
    CHECK(entry_count == 1 && entries[0].status == IF_DRM_KEY_RELEASED);
    CHECK(if_drm_core_decrypt(core, csid, KID, 16, iv8, 8, IF_DRM_SCHEME_CENC, 0, 0, ct, out, 32, NULL, 0) == IF_DRM_ERR_NO_KEY);
    if_drm_core_destroy(core);

}

static void v2_and_mse_tests(void) {
    IllcaDrmSoftwareDevice sw;
    IllcaDrmDevice device;
    if_drm_software_device_init(&sw, KEK, ISSUER, DEVICE_ID, &device);
    uint8_t seed1[32], seed2[32], seed_bad[32];
    for (int i = 0; i < 32; i++) { seed1[i] = (uint8_t)(0x40 + i); seed2[i] = (uint8_t)(0x80 + i); seed_bad[i] = (uint8_t)(0xc0 + i); }
    IllcaDrmLicenseInfo info = base_info();
    uint8_t lic2[IF_DRM_LICENSE_V2_LEN];
    uint8_t pub1[32];
    CHECK(if_drm_license_issue_v2(&device, seed1, &info, 1, 1200, CONTENT_KEY, lic2, pub1) == IF_OK);
    CHECK(memcmp(lic2, "ADL2", 4) == 0 && lic2[4] == 2 && lic2[6] == IF_DRM_SIG_ED25519);
    uint8_t pub_check[32];
    CHECK(if_drm_issuer_public_key(seed1, pub_check) == IF_OK && memcmp(pub_check, pub1, 32) == 0);

    IllcaDrmIssuerKey issuers[2];
    memset(issuers, 0, sizeof(issuers));
    memcpy(issuers[0].issuer_id, info.issuer_id, 16);
    memcpy(issuers[0].public_key, pub1, 32);
    issuers[0].key_epoch = 1;
    issuers[0].not_before = 1000;
    issuers[0].expires = 3000;
    uint8_t pub2[32];
    CHECK(if_drm_issuer_public_key(seed2, pub2) == IF_OK);
    memcpy(issuers[1].issuer_id, info.issuer_id, 16);
    memcpy(issuers[1].public_key, pub2, 32);
    issuers[1].key_epoch = 2;
    issuers[1].not_before = 1400;

    IllcaDrmVerifyOptionsV2 vopts;
    memset(&vopts, 0, sizeof(vopts));
    vopts.base = base_opts();
    vopts.issuers = issuers;
    vopts.issuer_count = 2;
    IllcaDrmLicenseInfoV2 got2;
    uint8_t got_key[16];
    CHECK(if_drm_license_verify_v2(&device, lic2, sizeof(lic2), &vopts, &got2, got_key) == IF_OK);
    CHECK(memcmp(got_key, CONTENT_KEY, 16) == 0 && got2.key_epoch == 1 && got2.issued_at == 1200);
    CHECK(got2.sig_alg == IF_DRM_SIG_ED25519 && memcmp(got2.issuer_public_key, pub1, 32) == 0);
    CHECK(memcmp(got2.info.kid, KID, 16) == 0 && got2.info.expires == 2000);

    uint8_t tampered[IF_DRM_LICENSE_V2_LEN];
    memcpy(tampered, lic2, sizeof(tampered));
    tampered[90] ^= 1;
    CHECK(if_drm_license_verify_v2(&device, tampered, sizeof(tampered), &vopts, NULL, NULL) == IF_DRM_ERR_SIGNATURE);
    memcpy(tampered, lic2, sizeof(tampered));
    tampered[200] ^= 1;
    CHECK(if_drm_license_verify_v2(&device, tampered, sizeof(tampered), &vopts, NULL, NULL) == IF_DRM_ERR_SIGNATURE);
    memcpy(tampered, lic2, sizeof(tampered));
    tampered[6] = 9;
    CHECK(if_drm_license_verify_v2(&device, tampered, sizeof(tampered), &vopts, NULL, NULL) == IF_DRM_ERR_FORMAT);
    CHECK(if_drm_license_verify_v2(&device, lic2, sizeof(lic2) - 1, &vopts, NULL, NULL) == IF_DRM_ERR_FORMAT);

    uint8_t lic_bad[IF_DRM_LICENSE_V2_LEN];
    CHECK(if_drm_license_issue_v2(&device, seed_bad, &info, 1, 1200, CONTENT_KEY, lic_bad, NULL) == IF_OK);
    CHECK(if_drm_license_verify_v2(&device, lic_bad, sizeof(lic_bad), &vopts, NULL, NULL) == IF_DRM_ERR_SIGNATURE);
    IllcaDrmVerifyOptionsV2 no_trust = vopts;
    no_trust.issuers = NULL;
    no_trust.issuer_count = 0;
    CHECK(if_drm_license_verify_v2(&device, lic2, sizeof(lic2), &no_trust, NULL, NULL) == IF_DRM_ERR_SIGNATURE);
    CHECK(if_drm_license_verify_v2(&device, lic2, sizeof(lic2), NULL, NULL, NULL) == IF_DRM_ERR_SIGNATURE);

    uint8_t lic_epoch2[IF_DRM_LICENSE_V2_LEN];
    CHECK(if_drm_license_issue_v2(&device, seed2, &info, 2, 1500, CONTENT_KEY, lic_epoch2, NULL) == IF_OK);
    CHECK(if_drm_license_verify_v2(&device, lic_epoch2, sizeof(lic_epoch2), &vopts, NULL, got_key) == IF_OK);
    IllcaDrmVerifyOptionsV2 rotated = vopts;
    rotated.min_key_epoch = 2;
    CHECK(if_drm_license_verify_v2(&device, lic2, sizeof(lic2), &rotated, NULL, NULL) == IF_DRM_ERR_REVOKED);
    CHECK(if_drm_license_verify_v2(&device, lic_epoch2, sizeof(lic_epoch2), &rotated, NULL, NULL) == IF_OK);
    issuers[0].revoked = 1;
    CHECK(if_drm_license_verify_v2(&device, lic2, sizeof(lic2), &vopts, NULL, NULL) == IF_DRM_ERR_REVOKED);
    issuers[0].revoked = 0;
    uint8_t lic_early[IF_DRM_LICENSE_V2_LEN];
    CHECK(if_drm_license_issue_v2(&device, seed1, &info, 1, 900, CONTENT_KEY, lic_early, NULL) == IF_OK);
    CHECK(if_drm_license_verify_v2(&device, lic_early, sizeof(lic_early), &vopts, NULL, NULL) == IF_DRM_ERR_SIGNATURE);

    IllcaDrmVerifyOptionsV2 expired = vopts;
    expired.base.now = 2000;
    CHECK(if_drm_license_verify_v2(&device, lic2, sizeof(lic2), &expired, &got2, NULL) == IF_DRM_ERR_EXPIRED);
    CHECK(got2.key_epoch == 1);
    uint8_t revoked_license[1][16];
    memset(revoked_license[0], 0x51, 16);
    IllcaDrmVerifyOptionsV2 revoked = vopts;
    revoked.base.revoked_license_ids = revoked_license;
    revoked.base.revoked_license_count = 1;
    CHECK(if_drm_license_verify_v2(&device, lic2, sizeof(lic2), &revoked, NULL, NULL) == IF_DRM_ERR_REVOKED);
    uint8_t other_id[16];
    memset(other_id, 0x99, 16);
    IllcaDrmSoftwareDevice sw_other;
    IllcaDrmDevice device_other;
    if_drm_software_device_init(&sw_other, KEK, ISSUER, other_id, &device_other);
    CHECK(if_drm_license_verify_v2(&device_other, lic2, sizeof(lic2), &vopts, NULL, NULL) == IF_DRM_ERR_DEVICE);
    IllcaDrmVerifyOptionsV2 policy = vopts;
    policy.base.width = 3840;
    CHECK(if_drm_license_verify_v2(&device, lic2, sizeof(lic2), &policy, NULL, NULL) == IF_DRM_ERR_POLICY);

    uint8_t lic1[IF_DRM_LICENSE_LEN];
    CHECK(if_drm_license_issue(&device, &info, CONTENT_KEY, lic1) == IF_OK);
    IllcaDrmLicenseInfo got1;
    CHECK(if_drm_license_verify_any(&device, lic1, sizeof(lic1), &vopts, &got1, got_key) == IF_OK);
    CHECK(if_drm_license_verify_any(&device, lic2, sizeof(lic2), &vopts, &got1, got_key) == IF_OK);
    CHECK(memcmp(got1.kid, KID, 16) == 0 && memcmp(got_key, CONTENT_KEY, 16) == 0);

    const IllcaDrmKeySystem *aks = if_drm_key_system_find("app.kyrokageame.illca.drm");
    uint8_t pssh[56];
    size_t pssh_len;
    x_make_pssh("app.kyrokageame.illca.drm", pssh, &pssh_len);
    CHECK(aks != NULL);
    uint8_t message[1024];
    size_t message_len = 0;
    int message_type = -1;
    int eme_error = -1;
    IllcaDrmRoute route;
    IllcaDrmDecryptPlan plan;
    uint8_t pt[64], ct[64], out[64];
    for (int i = 0; i < 64; i++) pt[i] = (uint8_t)(i * 3 + 1);
    uint8_t iv16[16];
    for (int i = 0; i < 16; i++) iv16[i] = (uint8_t)(0xa0 + i);
    IllcaDrmSubsample subs[2] = {{5, 27}, {4, 28}};

    IllcaDrmEmeOptions eopts;
    memset(&eopts, 0, sizeof(eopts));
    eopts.issuers = issuers;
    eopts.issuer_count = 2;
    IllcaDrmEme *eme = if_drm_eme_open_ex("app.kyrokageame.illca.drm", NULL, &device, NULL, &eopts, 0, 1500,
                                                   IF_DRM_SESSION_TEMPORARY, IF_DRM_INIT_CENC,
                                                   pssh, pssh_len, message, sizeof(message),
                                                   &message_len, &message_type, &route, &eme_error);
    CHECK(eme != NULL && eme_error == IF_OK);
    CHECK(if_drm_decrypt_plan(&route, IF_DRM_SCHEME_CENC, &plan) == IF_OK);
    CHECK(plan.plan == IF_DRM_PLAN_RAW_CORE && plan.can_read_plaintext == 1 && plan.requires_secure_decoder == 0);
    uint8_t mixed[IF_DRM_LICENSE_LEN + IF_DRM_LICENSE_V2_LEN];
    memcpy(mixed, lic1, sizeof(lic1));
    memcpy(mixed + sizeof(lic1), lic2, sizeof(lic2));
    CHECK(if_drm_eme_update(eme, mixed, sizeof(mixed)) == IF_OK);
    CHECK(if_drm_cenc_crypt(CONTENT_KEY, iv16, 16, pt, ct, 64, subs, 2) == IF_OK);
    CHECK(if_drm_eme_decrypt(eme, KID, 16, iv16, 16, IF_DRM_SCHEME_CENC, 0, 0, ct, out, 64, subs, 2) == IF_OK);
    CHECK(memcmp(out, pt, 64) == 0);
    if_drm_eme_destroy(eme);

    eme = if_drm_eme_open("app.kyrokageame.illca.drm", NULL, &device, NULL, 0, 1500,
                                IF_DRM_SESSION_TEMPORARY, IF_DRM_INIT_CENC,
                                pssh, pssh_len, message, sizeof(message),
                                &message_len, &message_type, &route, &eme_error);
    CHECK(eme != NULL);
    CHECK(if_drm_eme_update(eme, lic2, sizeof(lic2)) == IF_DRM_ERR_SIGNATURE);
    CHECK(if_drm_eme_set_issuers(eme, issuers, 2, 2) == IF_OK);
    CHECK(if_drm_eme_update(eme, lic2, sizeof(lic2)) == IF_DRM_ERR_REVOKED);
    CHECK(if_drm_eme_update(eme, lic_epoch2, sizeof(lic_epoch2)) == IF_OK);
    CHECK(if_drm_eme_decrypt(eme, KID, 16, iv16, 16, IF_DRM_SCHEME_CENC, 0, 0, ct, out, 64, subs, 2) == IF_OK);
    CHECK(memcmp(out, pt, 64) == 0);
    if_drm_eme_destroy(eme);

    char base[128], dir[160], cmd[320];
    snprintf(base, sizeof(base), "/tmp/illca-drm-v2-%d", (int)getpid());
    snprintf(dir, sizeof(dir), "%s/drm", base);
    snprintf(cmd, sizeof(cmd), "rm -rf %s && mkdir -p %s", base, base);
    (void)system(cmd);
    IllcaDrmFileStorage fs;
    IllcaDrmStorage storage;
    CHECK(if_drm_file_storage_init(&fs, dir, &storage) == IF_OK);
    memset(&eopts, 0, sizeof(eopts));
    eopts.storage = &storage;
    eopts.issuers = issuers;
    eopts.issuer_count = 2;
    eme = if_drm_eme_open_ex("app.kyrokageame.illca.drm", NULL, &device, NULL, &eopts, 0, 1500,
                                   IF_DRM_SESSION_PERSISTENT_LICENSE, IF_DRM_INIT_CENC,
                                   pssh, pssh_len, message, sizeof(message),
                                   &message_len, &message_type, &route, &eme_error);
    CHECK(eme != NULL && eme_error == IF_OK);
    char sid[128];
    snprintf(sid, sizeof(sid), "%s", if_drm_eme_session_id(eme));
    CHECK(if_drm_eme_update(eme, lic2, sizeof(lic2)) == IF_OK);
    CHECK(if_drm_eme_close(eme) == IF_OK);
    if_drm_eme_destroy(eme);
    eme = if_drm_eme_load_ex("app.kyrokageame.illca.drm", NULL, &device, NULL, &storage, &eopts, 0, 1500,
                                   sid, message, sizeof(message), &message_len, &message_type, &route, &eme_error);
    CHECK(eme != NULL && eme_error == IF_OK);
    CHECK(if_drm_eme_decrypt(eme, KID, 16, iv16, 16, IF_DRM_SCHEME_CENC, 0, 0, ct, out, 64, subs, 2) == IF_OK);
    CHECK(memcmp(out, pt, 64) == 0);
    CHECK(if_drm_eme_remove_ex(eme, message, sizeof(message), &message_len, &message_type) == IF_OK);
    if_drm_eme_destroy(eme);

    char kid_b64[64], key_b64[64];
    size_t kid_b64_len = 0, key_b64_len = 0;
    CHECK(if_drm_base64url_encode(KID, 16, kid_b64, sizeof(kid_b64) - 1, &kid_b64_len) == IF_OK);
    kid_b64[kid_b64_len] = 0;
    CHECK(if_drm_base64url_encode(CONTENT_KEY, 16, key_b64, sizeof(key_b64) - 1, &key_b64_len) == IF_OK);
    key_b64[key_b64_len] = 0;
    char init_keyids[256], jwk[512];
    snprintf(init_keyids, sizeof(init_keyids), "{\"kids\":[\"%s\"]}", kid_b64);
    snprintf(jwk, sizeof(jwk), "{\"keys\":[{\"kty\":\"oct\",\"kid\":\"%s\",\"k\":\"%s\"}],\"type\":\"temporary\"}", kid_b64, key_b64);
    eme = if_drm_eme_open("org.w3.clearkey", NULL, NULL, NULL, 0, 1500,
                                IF_DRM_SESSION_TEMPORARY, IF_DRM_INIT_KEYIDS,
                                (const uint8_t *)init_keyids, strlen(init_keyids),
                                message, sizeof(message), &message_len, &message_type, &route, &eme_error);
    CHECK(eme != NULL && eme_error == IF_OK);
    CHECK(if_drm_decrypt_plan(&route, IF_DRM_SCHEME_CBCS, &plan) == IF_OK);
    CHECK(plan.plan == IF_DRM_PLAN_RAW_CORE && plan.can_read_plaintext == 1);
    CHECK(if_drm_eme_update(eme, (const uint8_t *)jwk, strlen(jwk)) == IF_OK);
    CHECK(if_drm_cbcs_encrypt(CONTENT_KEY, iv16, 16, 1, 9, pt, ct, 64, subs, 2) == IF_OK);
    CHECK(if_drm_eme_decrypt(eme, KID, 16, iv16, 16, IF_DRM_SCHEME_CBCS, 1, 9, ct, out, 64, subs, 2) == IF_OK);
    CHECK(memcmp(out, pt, 64) == 0);
    if_drm_eme_destroy(eme);
    if_drm_software_device_wipe(&sw);
}


static size_t make_rsa_blob(uint8_t *out, const uint8_t *second, size_t second_len) {
    out[0] = (uint8_t)(sizeof(RSA_TEST_N) >> 8);
    out[1] = (uint8_t)sizeof(RSA_TEST_N);
    memcpy(out + 2, RSA_TEST_N, sizeof(RSA_TEST_N));
    size_t pos = 2 + sizeof(RSA_TEST_N);
    out[pos] = (uint8_t)(second_len >> 8);
    out[pos + 1] = (uint8_t)second_len;
    memcpy(out + pos + 2, second, second_len);
    return pos + 2 + second_len;
}

static void v3_and_trust_tests(void) {
    IllcaDrmSoftwareDevice sw;
    IllcaDrmDevice device;
    if_drm_software_device_init(&sw, KEK, ISSUER, DEVICE_ID, &device);
    IllcaDrmLicenseInfo info = base_info();

    uint8_t ec_pub[65];
    CHECK(if_drm_ecdsa_p256_public_key(EC_TEST_PRIV, ec_pub) == IF_OK);
    CHECK(memcmp(ec_pub, EC_TEST_PUB, 65) == 0);
    uint8_t zero_priv[32] = {0};
    CHECK(if_drm_ecdsa_p256_public_key(zero_priv, ec_pub) == IF_ERR_INVALID);

    uint8_t rsa_pub[544], rsa_priv[544];
    static const uint8_t rsa_e[3] = {0x01, 0x00, 0x01};
    size_t rsa_pub_len = make_rsa_blob(rsa_pub, rsa_e, sizeof(rsa_e));
    size_t rsa_priv_len = make_rsa_blob(rsa_priv, RSA_TEST_D, sizeof(RSA_TEST_D));
    CHECK(rsa_pub_len == 2 + 256 + 2 + 3);

    uint8_t ed_seed[32], ed_pub[32];
    for (int i = 0; i < 32; i++) ed_seed[i] = (uint8_t)(0x40 + i);
    CHECK(if_drm_issuer_public_key(ed_seed, ed_pub) == IF_OK);

    IllcaDrmIssuerSigningKey ec_sign = {IF_DRM_SIG_ECDSA_P256_SHA256, EC_TEST_PRIV, 32, EC_TEST_PUB, 65};
    IllcaDrmIssuerSigningKey rsa_pkcs1_sign = {IF_DRM_SIG_RSA_PKCS1_SHA256, rsa_priv, rsa_priv_len, rsa_pub, rsa_pub_len};
    IllcaDrmIssuerSigningKey rsa_pss_sign = {IF_DRM_SIG_RSA_PSS_SHA256, rsa_priv, rsa_priv_len, rsa_pub, rsa_pub_len};
    IllcaDrmIssuerSigningKey ed_sign = {IF_DRM_SIG_ED25519, ed_seed, 32, ed_pub, 32};

    IllcaDrmIssuerKeyV3 issuers[4];
    memset(issuers, 0, sizeof(issuers));
    const IllcaDrmIssuerSigningKey *signs[4] = {&ec_sign, &rsa_pkcs1_sign, &rsa_pss_sign, &ed_sign};
    for (int i = 0; i < 4; i++) {
        memcpy(issuers[i].issuer_id, info.issuer_id, 16);
        issuers[i].sig_alg = signs[i]->sig_alg;
        issuers[i].key_epoch = (uint32_t)(i + 1);
        issuers[i].not_before = 1000;
        issuers[i].expires = 3000;
        issuers[i].public_key_len = signs[i]->public_key_len;
        memcpy(issuers[i].public_key, signs[i]->public_key, signs[i]->public_key_len);
    }

    IllcaDrmVerifyOptionsV3 vopts;
    memset(&vopts, 0, sizeof(vopts));
    vopts.base = base_opts();
    vopts.issuers_v3 = issuers;
    vopts.issuer_v3_count = 4;

    uint8_t licenses[4][IF_DRM_MAX_LICENSE_LEN];
    size_t license_lens[4] = {0, 0, 0, 0};
    for (int i = 0; i < 4; i++) {
        CHECK(if_drm_license_issue_v3(&device, signs[i], &info, (uint32_t)(i + 1), 1200,
                                            CONTENT_KEY, licenses[i], sizeof(licenses[i]), &license_lens[i]) == IF_OK);
        CHECK(memcmp(licenses[i], "ADL3", 4) == 0 && licenses[i][4] == 3);
        CHECK(licenses[i][6] == (uint8_t)signs[i]->sig_alg);
        size_t declared = 0;
        CHECK(if_drm_license_length(licenses[i], license_lens[i], &declared) == IF_OK && declared == license_lens[i]);
        uint8_t kid_out[16];
        CHECK(if_drm_license_kid(licenses[i], license_lens[i], kid_out) == IF_OK && memcmp(kid_out, KID, 16) == 0);
        IllcaDrmLicenseInfoV3 got;
        uint8_t got_key[16];
        CHECK(if_drm_license_verify_v3(&device, licenses[i], license_lens[i], &vopts, &got, got_key) == IF_OK);
        CHECK(memcmp(got_key, CONTENT_KEY, 16) == 0);
        CHECK(got.sig_alg == signs[i]->sig_alg && got.key_epoch == (uint32_t)(i + 1) && got.issued_at == 1200);
        CHECK(got.issuer_public_key_len == signs[i]->public_key_len);
        CHECK(memcmp(got.info.kid, KID, 16) == 0 && got.info.expires == 2000 && got.info.scheme == IF_DRM_SCHEME_CENC);
        IllcaDrmLicenseInfo got_any;
        CHECK(if_drm_license_verify_any_v3(&device, licenses[i], license_lens[i], &vopts, &got_any, got_key) == IF_OK);
    }
    CHECK(license_lens[1] > 600 && license_lens[2] > 600);
    CHECK(license_lens[0] < license_lens[1]);

    size_t need_len = 0;
    CHECK(if_drm_license_issue_v3(&device, &ec_sign, &info, 1, 1200, CONTENT_KEY,
                                        licenses[0], 16, &need_len) == IF_DRM_ERR_BUFFER);
    CHECK(need_len > 16);

    uint8_t tampered[IF_DRM_MAX_LICENSE_LEN];
    memcpy(tampered, licenses[0], license_lens[0]);
    tampered[20] ^= 1;
    CHECK(if_drm_license_verify_v3(&device, tampered, license_lens[0], &vopts, NULL, NULL) == IF_DRM_ERR_SIGNATURE);
    memcpy(tampered, licenses[1], license_lens[1]);
    tampered[license_lens[1] - 1] ^= 1;
    CHECK(if_drm_license_verify_v3(&device, tampered, license_lens[1], &vopts, NULL, NULL) == IF_DRM_ERR_SIGNATURE);
    memcpy(tampered, licenses[2], license_lens[2]);
    tampered[30] ^= 1;
    CHECK(if_drm_license_verify_v3(&device, tampered, license_lens[2], &vopts, NULL, NULL) == IF_DRM_ERR_SIGNATURE);
    memcpy(tampered, licenses[0], license_lens[0]);
    tampered[7] = 1;
    CHECK(if_drm_license_verify_v3(&device, tampered, license_lens[0], &vopts, NULL, NULL) == IF_DRM_ERR_FORMAT);
    CHECK(if_drm_license_verify_v3(&device, licenses[0], license_lens[0] - 1, &vopts, NULL, NULL) == IF_DRM_ERR_FORMAT);
    memcpy(tampered, licenses[0], license_lens[0]);
    tampered[12] = 99;
    CHECK(if_drm_license_verify_v3(&device, tampered, license_lens[0], &vopts, NULL, NULL) == IF_DRM_ERR_FORMAT);

    IllcaDrmVerifyOptionsV3 no_trust = vopts;
    no_trust.issuers_v3 = NULL;
    no_trust.issuer_v3_count = 0;
    CHECK(if_drm_license_verify_v3(&device, licenses[0], license_lens[0], &no_trust, NULL, NULL) == IF_DRM_ERR_SIGNATURE);
    CHECK(if_drm_license_verify_v3(&device, licenses[0], license_lens[0], NULL, NULL, NULL) == IF_DRM_ERR_SIGNATURE);

    IllcaDrmVerifyOptionsV3 rotated = vopts;
    rotated.min_key_epoch = 2;
    CHECK(if_drm_license_verify_v3(&device, licenses[0], license_lens[0], &rotated, NULL, NULL) == IF_DRM_ERR_REVOKED);
    CHECK(if_drm_license_verify_v3(&device, licenses[1], license_lens[1], &rotated, NULL, NULL) == IF_OK);
    issuers[0].revoked = 1;
    CHECK(if_drm_license_verify_v3(&device, licenses[0], license_lens[0], &vopts, NULL, NULL) == IF_DRM_ERR_REVOKED);
    issuers[0].revoked = 0;

    uint8_t early[IF_DRM_MAX_LICENSE_LEN];
    size_t early_len = 0;
    CHECK(if_drm_license_issue_v3(&device, &ec_sign, &info, 1, 900, CONTENT_KEY,
                                        early, sizeof(early), &early_len) == IF_OK);
    CHECK(if_drm_license_verify_v3(&device, early, early_len, &vopts, NULL, NULL) == IF_DRM_ERR_SIGNATURE);

    IllcaDrmVerifyOptionsV3 expired = vopts;
    expired.base.now = 2000;
    IllcaDrmLicenseInfoV3 got_exp;
    CHECK(if_drm_license_verify_v3(&device, licenses[0], license_lens[0], &expired, &got_exp, NULL) == IF_DRM_ERR_EXPIRED);
    CHECK(got_exp.key_epoch == 1 && got_exp.info.expires == 2000);
    IllcaDrmVerifyOptionsV3 not_yet = vopts;
    not_yet.base.now = 500;
    CHECK(if_drm_license_verify_v3(&device, licenses[0], license_lens[0], &not_yet, NULL, NULL) == IF_DRM_ERR_NOT_YET_VALID);

    uint8_t revoked_license[1][16];
    memset(revoked_license[0], 0x51, 16);
    IllcaDrmVerifyOptionsV3 revoked = vopts;
    revoked.base.revoked_license_ids = revoked_license;
    revoked.base.revoked_license_count = 1;
    CHECK(if_drm_license_verify_v3(&device, licenses[0], license_lens[0], &revoked, NULL, NULL) == IF_DRM_ERR_REVOKED);
    uint8_t revoked_kid[1][16];
    memcpy(revoked_kid[0], KID, 16);
    IllcaDrmVerifyOptionsV3 revoked_k = vopts;
    revoked_k.base.revoked_kids = revoked_kid;
    revoked_k.base.revoked_kid_count = 1;
    CHECK(if_drm_license_verify_v3(&device, licenses[1], license_lens[1], &revoked_k, NULL, NULL) == IF_DRM_ERR_REVOKED);

    uint8_t other_id[16];
    memset(other_id, 0x99, 16);
    IllcaDrmSoftwareDevice sw_other;
    IllcaDrmDevice device_other;
    if_drm_software_device_init(&sw_other, KEK, ISSUER, other_id, &device_other);
    CHECK(if_drm_license_verify_v3(&device_other, licenses[0], license_lens[0], &vopts, NULL, NULL) == IF_DRM_ERR_DEVICE);
    IllcaDrmVerifyOptionsV3 policy = vopts;
    policy.base.width = 3840;
    CHECK(if_drm_license_verify_v3(&device, licenses[0], license_lens[0], &policy, NULL, NULL) == IF_DRM_ERR_POLICY);
    IllcaDrmVerifyOptionsV3 require = vopts;
    require.base.require_policy_flags = IF_DRM_POLICY_HDCP_REQUIRED;
    CHECK(if_drm_license_verify_v3(&device, licenses[0], license_lens[0], &require, NULL, NULL) == IF_DRM_ERR_POLICY);

    uint8_t bad_kek[16];
    memset(bad_kek, 0x77, 16);
    IllcaDrmSoftwareDevice sw_bad;
    IllcaDrmDevice device_bad;
    if_drm_software_device_init(&sw_bad, bad_kek, ISSUER, DEVICE_ID, &device_bad);
    uint8_t got_key[16];
    CHECK(if_drm_license_verify_v3(&device_bad, licenses[0], license_lens[0], &vopts, NULL, got_key) == IF_DRM_ERR_UNWRAP);

    IllcaDrmIssuerKey legacy;
    memset(&legacy, 0, sizeof(legacy));
    memcpy(legacy.issuer_id, info.issuer_id, 16);
    memcpy(legacy.public_key, ed_pub, 32);
    legacy.key_epoch = 4;
    legacy.not_before = 1000;
    legacy.expires = 3000;
    IllcaDrmIssuerKeyV3 converted;
    CHECK(if_drm_issuer_key_v3_from_ed25519(&legacy, &converted) == IF_OK);
    CHECK(converted.sig_alg == IF_DRM_SIG_ED25519 && converted.public_key_len == 32 && converted.key_epoch == 4);
    CHECK(memcmp(converted.public_key, ed_pub, 32) == 0);

    uint8_t lic1[IF_DRM_LICENSE_LEN];
    CHECK(if_drm_license_issue(&device, &info, CONTENT_KEY, lic1) == IF_OK);
    uint8_t lic2[IF_DRM_LICENSE_V2_LEN];
    CHECK(if_drm_license_issue_v2(&device, ed_seed, &info, 4, 1200, CONTENT_KEY, lic2, NULL) == IF_OK);
    IllcaDrmVerifyOptionsV3 mixed_opts = vopts;
    mixed_opts.issuers = &legacy;
    mixed_opts.issuer_count = 1;
    IllcaDrmLicenseInfo got_any;
    CHECK(if_drm_license_verify_any_v3(&device, lic1, sizeof(lic1), &mixed_opts, &got_any, got_key) == IF_OK);
    CHECK(if_drm_license_verify_any_v3(&device, lic2, sizeof(lic2), &mixed_opts, &got_any, got_key) == IF_OK);
    CHECK(if_drm_license_verify_any_v3(&device, licenses[2], license_lens[2], &mixed_opts, &got_any, got_key) == IF_OK);
    CHECK(memcmp(got_key, CONTENT_KEY, 16) == 0);

    uint8_t root_seed[32], root_pub[32];
    for (int i = 0; i < 32; i++) root_seed[i] = (uint8_t)(0x90 + i);
    CHECK(if_drm_issuer_public_key(root_seed, root_pub) == IF_OK);
    IllcaDrmIssuerSigningKey root_sign = {IF_DRM_SIG_ED25519, root_seed, 32, root_pub, 32};
    uint8_t trust[IF_DRM_MAX_TRUST_LIST_LEN];
    size_t trust_len = 0;
    CHECK(if_drm_trust_list_build(&root_sign, 1, 1100, 5000, 1, issuers, 4,
                                        revoked_license, 1, NULL, 0,
                                        trust, sizeof(trust), &trust_len) == IF_OK);
    CHECK(memcmp(trust, "ADT1", 4) == 0);
    IllcaDrmTrustListInfo tinfo;
    IllcaDrmIssuerKeyV3 parsed_issuers[IF_DRM_MAX_ISSUERS_V3];
    size_t parsed_count = 0, parsed_rl = 0, parsed_rk = 0;
    uint8_t parsed_revoked[IF_DRM_MAX_REVOKED_IDS][16];
    CHECK(if_drm_trust_list_verify(IF_DRM_SIG_ED25519, root_pub, 32, trust, trust_len,
                                         1500, 0, &tinfo, parsed_issuers, IF_DRM_MAX_ISSUERS_V3,
                                         &parsed_count, parsed_revoked, IF_DRM_MAX_REVOKED_IDS, &parsed_rl,
                                         NULL, 0, &parsed_rk) == IF_OK);
    CHECK(tinfo.generation == 1 && tinfo.min_key_epoch == 1 && tinfo.issuer_count == 4);
    CHECK(parsed_count == 4 && parsed_rl == 1 && parsed_rk == 0);
    CHECK(memcmp(parsed_revoked[0], revoked_license[0], 16) == 0);
    CHECK(parsed_issuers[1].sig_alg == IF_DRM_SIG_RSA_PKCS1_SHA256);
    CHECK(parsed_issuers[1].public_key_len == rsa_pub_len);
    CHECK(memcmp(parsed_issuers[1].public_key, rsa_pub, rsa_pub_len) == 0);

    CHECK(if_drm_trust_list_verify(IF_DRM_SIG_ED25519, root_pub, 32, trust, trust_len,
                                         1500, 1, NULL, NULL, 0, NULL, NULL, 0, NULL, NULL, 0, NULL) == IF_DRM_ERR_REVOKED);
    CHECK(if_drm_trust_list_verify(IF_DRM_SIG_ED25519, root_pub, 32, trust, trust_len,
                                         5000, 0, NULL, NULL, 0, NULL, NULL, 0, NULL, NULL, 0, NULL) == IF_DRM_ERR_EXPIRED);
    CHECK(if_drm_trust_list_verify(IF_DRM_SIG_ED25519, root_pub, 32, trust, trust_len,
                                         1000, 0, NULL, NULL, 0, NULL, NULL, 0, NULL, NULL, 0, NULL) == IF_DRM_ERR_NOT_YET_VALID);
    CHECK(if_drm_trust_list_verify(IF_DRM_SIG_ED25519, ed_pub, 32, trust, trust_len,
                                         1500, 0, NULL, NULL, 0, NULL, NULL, 0, NULL, NULL, 0, NULL) == IF_DRM_ERR_SIGNATURE);
    uint8_t trust_tampered[IF_DRM_MAX_TRUST_LIST_LEN];
    memcpy(trust_tampered, trust, trust_len);
    trust_tampered[40] ^= 1;
    CHECK(if_drm_trust_list_verify(IF_DRM_SIG_ED25519, root_pub, 32, trust_tampered, trust_len,
                                         1500, 0, NULL, NULL, 0, NULL, NULL, 0, NULL, NULL, 0, NULL) == IF_DRM_ERR_SIGNATURE);
    size_t small_count = 0;
    CHECK(if_drm_trust_list_verify(IF_DRM_SIG_ED25519, root_pub, 32, trust, trust_len,
                                         1500, 0, &tinfo, parsed_issuers, 2, &small_count,
                                         NULL, 0, NULL, NULL, 0, NULL) == IF_DRM_ERR_BUFFER);
    CHECK(small_count == 4 && tinfo.issuer_count == 4);

    IllcaDrmIssuerSigningKey ec_root = {IF_DRM_SIG_ECDSA_P256_SHA256, EC_TEST_PRIV, 32, EC_TEST_PUB, 65};
    uint8_t trust_ec[IF_DRM_MAX_TRUST_LIST_LEN];
    size_t trust_ec_len = 0;
    CHECK(if_drm_trust_list_build(&ec_root, 1, 1100, 0, 0, issuers, 1, NULL, 0, NULL, 0,
                                        trust_ec, sizeof(trust_ec), &trust_ec_len) == IF_OK);
    CHECK(if_drm_trust_list_verify(IF_DRM_SIG_ECDSA_P256_SHA256, EC_TEST_PUB, 65,
                                         trust_ec, trust_ec_len, 1500, 0, &tinfo,
                                         parsed_issuers, IF_DRM_MAX_ISSUERS_V3, &parsed_count,
                                         NULL, 0, NULL, NULL, 0, NULL) == IF_OK);
    CHECK(parsed_count == 1 && tinfo.expires == 0);

    uint8_t pssh[56];
    size_t pssh_len;
    x_make_pssh("app.kyrokageame.illca.drm", pssh, &pssh_len);
    uint8_t message[1024];
    size_t message_len = 0;
    int message_type = -1;
    int eme_error = -1;
    IllcaDrmRoute route;
    IllcaDrmDecryptPlan plan;
    uint8_t pt[64], ct[64], out[64];
    for (int i = 0; i < 64; i++) pt[i] = (uint8_t)(i * 5 + 2);
    uint8_t iv16[16];
    for (int i = 0; i < 16; i++) iv16[i] = (uint8_t)(0xb0 + i);
    IllcaDrmSubsample subs[2] = {{5, 27}, {4, 28}};
    CHECK(if_drm_cenc_crypt(CONTENT_KEY, iv16, 16, pt, ct, 64, subs, 2) == IF_OK);

    IllcaDrmEmeOptions eopts;
    memset(&eopts, 0, sizeof(eopts));
    eopts.issuers_v3 = issuers;
    eopts.issuer_v3_count = 4;
    IllcaDrmEme *eme = if_drm_eme_open_ex("app.kyrokageame.illca.drm", NULL, &device, NULL, &eopts, 0, 1500,
                                                   IF_DRM_SESSION_TEMPORARY, IF_DRM_INIT_CENC,
                                                   pssh, pssh_len, message, sizeof(message),
                                                   &message_len, &message_type, &route, &eme_error);
    CHECK(eme != NULL && eme_error == IF_OK);
    CHECK(if_drm_decrypt_plan(&route, IF_DRM_SCHEME_CENC, &plan) == IF_OK);
    CHECK(plan.plan == IF_DRM_PLAN_RAW_CORE && plan.can_read_plaintext == 1);
    uint8_t mixed[IF_DRM_LICENSE_LEN + IF_DRM_MAX_LICENSE_LEN];
    memcpy(mixed, lic1, sizeof(lic1));
    memcpy(mixed + sizeof(lic1), licenses[0], license_lens[0]);
    CHECK(if_drm_eme_update(eme, mixed, sizeof(lic1) + license_lens[0]) == IF_OK);
    CHECK(if_drm_eme_decrypt(eme, KID, 16, iv16, 16, IF_DRM_SCHEME_CENC, 0, 0, ct, out, 64, subs, 2) == IF_OK);
    CHECK(memcmp(out, pt, 64) == 0);
    if_drm_eme_destroy(eme);

    eme = if_drm_eme_open("app.kyrokageame.illca.drm", NULL, &device, NULL, 0, 1500,
                                IF_DRM_SESSION_TEMPORARY, IF_DRM_INIT_CENC,
                                pssh, pssh_len, message, sizeof(message),
                                &message_len, &message_type, &route, &eme_error);
    CHECK(eme != NULL);
    CHECK(if_drm_eme_update(eme, licenses[1], license_lens[1]) == IF_DRM_ERR_SIGNATURE);
    CHECK(if_drm_eme_apply_trust_list(eme, IF_DRM_SIG_ED25519, root_pub, 32,
                                            trust, trust_len, 1500, 0, &tinfo) == IF_OK);
    CHECK(tinfo.generation == 1);
    CHECK(if_drm_eme_apply_trust_list(eme, IF_DRM_SIG_ED25519, root_pub, 32,
                                            trust, trust_len, 1500, 0, NULL) == IF_DRM_ERR_REVOKED);
    CHECK(if_drm_eme_update(eme, licenses[1], license_lens[1]) == IF_DRM_ERR_REVOKED);
    IllcaDrmLicenseInfo info2 = base_info();
    memset(info2.license_id, 0x61, 16);
    uint8_t rsa_lic[IF_DRM_MAX_LICENSE_LEN];
    size_t rsa_lic_len = 0;
    CHECK(if_drm_license_issue_v3(&device, &rsa_pkcs1_sign, &info2, 2, 1200, CONTENT_KEY,
                                        rsa_lic, sizeof(rsa_lic), &rsa_lic_len) == IF_OK);
    CHECK(if_drm_eme_update(eme, rsa_lic, rsa_lic_len) == IF_OK);
    CHECK(if_drm_eme_decrypt(eme, KID, 16, iv16, 16, IF_DRM_SCHEME_CENC, 0, 0, ct, out, 64, subs, 2) == IF_OK);
    CHECK(memcmp(out, pt, 64) == 0);
    if_drm_eme_destroy(eme);

    char base[128], dir[160], cmd[320];
    snprintf(base, sizeof(base), "/tmp/illca-drm-v3-%d", (int)getpid());
    snprintf(dir, sizeof(dir), "%s/drm", base);
    snprintf(cmd, sizeof(cmd), "rm -rf %s && mkdir -p %s", base, base);
    (void)system(cmd);
    IllcaDrmFileStorage fs;
    IllcaDrmStorage storage;
    CHECK(if_drm_file_storage_init(&fs, dir, &storage) == IF_OK);
    memset(&eopts, 0, sizeof(eopts));
    eopts.storage = &storage;
    eopts.issuers_v3 = issuers;
    eopts.issuer_v3_count = 4;
    eme = if_drm_eme_open_ex("app.kyrokageame.illca.drm", NULL, &device, NULL, &eopts, 0, 1500,
                                   IF_DRM_SESSION_PERSISTENT_LICENSE, IF_DRM_INIT_CENC,
                                   pssh, pssh_len, message, sizeof(message),
                                   &message_len, &message_type, &route, &eme_error);
    CHECK(eme != NULL && eme_error == IF_OK);
    char sid[128];
    snprintf(sid, sizeof(sid), "%s", if_drm_eme_session_id(eme));
    CHECK(if_drm_eme_update(eme, rsa_lic, rsa_lic_len) == IF_OK);
    CHECK(if_drm_eme_close(eme) == IF_OK);
    if_drm_eme_destroy(eme);
    eme = if_drm_eme_load_ex("app.kyrokageame.illca.drm", NULL, &device, NULL, &storage, &eopts, 0, 1500,
                                   sid, message, sizeof(message), &message_len, &message_type, &route, &eme_error);
    CHECK(eme != NULL && eme_error == IF_OK);
    CHECK(if_drm_eme_decrypt(eme, KID, 16, iv16, 16, IF_DRM_SCHEME_CENC, 0, 0, ct, out, 64, subs, 2) == IF_OK);
    CHECK(memcmp(out, pt, 64) == 0);
    CHECK(if_drm_eme_remove_ex(eme, message, sizeof(message), &message_len, &message_type) == IF_OK);
    if_drm_eme_destroy(eme);
    if_drm_software_device_wipe(&sw);
    if_drm_software_device_wipe(&sw_other);
    if_drm_software_device_wipe(&sw_bad);
}

typedef struct {
    const char *present_ks;
    uint32_t schemes;
    int decrypt_mode;
    int fail_open;
    int decrypt_calls;
} BranchMock;

static int branch_probe(void *ctx, const char *ks, IllcaDrmPlatformCaps *caps) {
    BranchMock *m = (BranchMock *)ctx;
    memset(caps, 0, sizeof(*caps));
    if (m->present_ks && (strcmp(ks, m->present_ks) == 0 ||
        (strcmp(m->present_ks, "com.apple.fps") == 0 && strcmp(ks, "com.apple.fps.1_0") == 0))) {
        caps->present = 1;
        caps->schemes = m->schemes;
        caps->session_types = IF_DRM_SESSION_TEMPORARY | IF_DRM_SESSION_PERSISTENT_LICENSE;
        caps->max_robustness = IF_DRM_ROBUSTNESS_HW_ALL;
        caps->security_level = 3;
        strcpy(caps->security_level_name, "L1");
        caps->hdcp_max = 22;
        caps->persistent = 1;
        caps->distinctive_id = 1;
        caps->decrypt_mode = m->decrypt_mode;
    }
    return IF_OK;
}
static int branch_open(void *ctx, const char *ks, uint32_t st, int idt, const uint8_t *init, size_t init_len,
                       void **session_out, uint8_t *msg, size_t cap, size_t *len, int *type) {
    BranchMock *m = (BranchMock *)ctx;
    (void)ks; (void)st; (void)idt; (void)init; (void)init_len;
    if (m->fail_open) return IF_ERR_UNSUPPORTED;
    if (cap < 4) return IF_DRM_ERR_BUFFER;
    memcpy(msg, "BRCH", 4);
    *len = 4;
    *type = IF_DRM_MSG_LICENSE_REQUEST;
    *session_out = (void *)0x5678;
    return IF_OK;
}
static int branch_update(void *ctx, void *session, const uint8_t *resp, size_t len) {
    (void)ctx; (void)resp; (void)len;
    return session == (void *)0x5678 ? IF_OK : IF_ERR_INVALID;
}
static int branch_close(void *ctx, void *session) {
    (void)ctx;
    return session == (void *)0x5678 ? IF_OK : IF_ERR_INVALID;
}
static int branch_decrypt(void *ctx, void *session, const uint8_t *kid, size_t kid_len, const uint8_t *iv,
                          size_t iv_len, uint32_t scheme, uint32_t cbb, uint32_t sbb, const uint8_t *in,
                          uint8_t *out, size_t len, const IllcaDrmSubsample *subs, size_t sub_count) {
    BranchMock *m = (BranchMock *)ctx;
    (void)kid; (void)kid_len;
    if (session != (void *)0x5678) return IF_ERR_INVALID;
    if (m->decrypt_mode != IF_DRM_DECRYPT_RAW) return IF_ERR_UNSUPPORTED;
    m->decrypt_calls++;
    return if_drm_decrypt_with_key(CONTENT_KEY, scheme, iv, iv_len, cbb, sbb, in, out, len, subs, sub_count);
}
static int branch_status(void *ctx, void *session, const uint8_t *kid, size_t kid_len,
                         int *status_out, uint64_t *expires_out) {
    (void)ctx; (void)kid; (void)kid_len;
    if (session != (void *)0x5678) return IF_ERR_INVALID;
    *status_out = IF_DRM_KEY_USABLE;
    *expires_out = 0;
    return IF_OK;
}
static int branch_distinctive(void *ctx, uint8_t out[16]) {
    (void)ctx;
    memset(out, 0x3c, 16);
    return IF_OK;
}

static IllcaDrmPlatformHost branch_host(BranchMock *m) {
    IllcaDrmPlatformHost host;
    memset(&host, 0, sizeof(host));
    host.ctx = m;
    host.name = "branch-mock";
    host.probe = branch_probe;
    host.open_session = branch_open;
    host.update_session = branch_update;
    host.close_session = branch_close;
    host.remove_session = branch_close;
    host.decrypt = branch_decrypt;
    host.key_status = branch_status;
    host.distinctive_id = branch_distinctive;
    return host;
}

static void eme_branch_tests(void) {
    IllcaDrmSoftwareDevice sw;
    IllcaDrmDevice device;
    if_drm_software_device_init(&sw, KEK, ISSUER, DEVICE_ID, &device);
    uint8_t message[1024];
    size_t message_len = 0;
    int message_type = -1;
    int eme_error = -1;
    IllcaDrmRoute route;
    IllcaDrmDecryptPlan plan;
    uint8_t pssh[56];
    size_t pssh_len;
    uint8_t pt[64], ct[64], out[64];
    for (int i = 0; i < 64; i++) pt[i] = (uint8_t)(i * 7 + 3);
    uint8_t iv16[16];
    for (int i = 0; i < 16; i++) iv16[i] = (uint8_t)(0xc0 + i);
    IllcaDrmSubsample subs[2] = {{5, 27}, {4, 28}};
    CHECK(if_drm_cenc_crypt(CONTENT_KEY, iv16, 16, pt, ct, 64, subs, 2) == IF_OK);

    const char *platform_only[3] = {"com.widevine.alpha", "com.microsoft.playready", "com.apple.fps"};
    for (int i = 0; i < 3; i++) {
        CHECK(if_drm_route(platform_only[i], NULL, 1, &route) == IF_OK);
        CHECK(route.advertise == 0 && route.route == IF_DRM_ROUTE_NONE);
        CHECK(if_drm_decrypt_plan(&route, IF_DRM_SCHEME_CENC, &plan) == IF_OK);
        CHECK(plan.plan == IF_DRM_PLAN_NONE && plan.can_read_plaintext == 0);
        x_make_pssh(platform_only[i], pssh, &pssh_len);
        IllcaDrmEme *eme = if_drm_eme_open(platform_only[i], NULL, &device, NULL, 1, 1500,
                                                    IF_DRM_SESSION_TEMPORARY, IF_DRM_INIT_CENC,
                                                    pssh, pssh_len, message, sizeof(message),
                                                    &message_len, &message_type, &route, &eme_error);
        CHECK(eme == NULL && eme_error == IF_DRM_ERR_NO_ROUTE);
    }

    BranchMock pr = {"com.microsoft.playready", IF_DRM_SCHEME_CENC | IF_DRM_SCHEME_CBCS,
                     IF_DRM_DECRYPT_RAW, 0, 0};
    IllcaDrmPlatformHost pr_host = branch_host(&pr);
    CHECK(if_drm_route("com.microsoft.playready", &pr_host, 0, &route) == IF_OK);
    CHECK(route.advertise == 1 && route.route == IF_DRM_ROUTE_PLATFORM && route.fallback_route == IF_DRM_ROUTE_NONE);
    CHECK(if_drm_decrypt_plan(&route, IF_DRM_SCHEME_CENC, &plan) == IF_OK);
    CHECK(plan.plan == IF_DRM_PLAN_RAW_PLATFORM && plan.can_read_plaintext == 1 && plan.requires_secure_decoder == 0);
    x_make_pssh("com.microsoft.playready", pssh, &pssh_len);
    IllcaDrmEme *eme = if_drm_eme_open("com.microsoft.playready", &pr_host, NULL, NULL, 0, 1500,
                                                IF_DRM_SESSION_TEMPORARY, IF_DRM_INIT_CENC,
                                                pssh, pssh_len, message, sizeof(message),
                                                &message_len, &message_type, &route, &eme_error);
    CHECK(eme != NULL && eme_error == IF_OK);
    CHECK(if_drm_eme_route(eme) == IF_DRM_ROUTE_PLATFORM);
    CHECK(if_drm_eme_update(eme, (const uint8_t *)"license", 7) == IF_OK);
    int status = -1;
    uint64_t expires = 99;
    CHECK(if_drm_eme_key_status(eme, KID, 16, &status, &expires) == IF_OK);
    CHECK(status == IF_DRM_KEY_USABLE && expires == 0);
    memset(out, 0, sizeof(out));
    CHECK(if_drm_eme_decrypt(eme, KID, 16, iv16, 16, IF_DRM_SCHEME_CENC, 0, 0, ct, out, 64, subs, 2) == IF_OK);
    CHECK(memcmp(out, pt, 64) == 0 && pr.decrypt_calls == 1);
    uint8_t did[16];
    CHECK(if_drm_eme_distinctive_id(eme, did) == IF_OK && did[0] == 0x3c);
    if_drm_eme_destroy(eme);

    BranchMock fp = {"com.apple.fps", IF_DRM_SCHEME_CBCS, IF_DRM_DECRYPT_SECURE_DECODE_ONLY, 0, 0};
    IllcaDrmPlatformHost fp_host = branch_host(&fp);
    CHECK(if_drm_route("com.apple.fps", &fp_host, 0, &route) == IF_OK);
    CHECK(route.advertise == 1 && route.route == IF_DRM_ROUTE_PLATFORM);
    CHECK(route.schemes == IF_DRM_SCHEME_CBCS);
    CHECK(if_drm_decrypt_plan(&route, IF_DRM_SCHEME_CENC, &plan) == IF_OK);
    CHECK(plan.plan == IF_DRM_PLAN_NONE);
    CHECK(if_drm_decrypt_plan(&route, IF_DRM_SCHEME_CBCS, &plan) == IF_OK);
    CHECK(plan.plan == IF_DRM_PLAN_SECURE_DECODE && plan.can_read_plaintext == 0 && plan.requires_secure_decoder == 1);
    x_make_pssh("com.apple.fps", pssh, &pssh_len);
    eme = if_drm_eme_open("com.apple.fps.1_0", &fp_host, NULL, NULL, 0, 1500,
                                IF_DRM_SESSION_TEMPORARY, IF_DRM_INIT_CENC,
                                pssh, pssh_len, message, sizeof(message),
                                &message_len, &message_type, &route, &eme_error);
    CHECK(eme != NULL && eme_error == IF_OK);
    CHECK(if_drm_eme_decrypt(eme, KID, 16, iv16, 16, IF_DRM_SCHEME_CBCS, 1, 9, ct, out, 64, subs, 2) == IF_ERR_UNSUPPORTED);
    CHECK(fp.decrypt_calls == 0);
    if_drm_eme_destroy(eme);

    BranchMock wv = {"com.widevine.alpha", IF_DRM_SCHEME_CENC, IF_DRM_DECRYPT_SECURE_DECODE_ONLY, 1, 0};
    IllcaDrmPlatformHost wv_host = branch_host(&wv);
    x_make_pssh("com.widevine.alpha", pssh, &pssh_len);
    eme = if_drm_eme_open("com.widevine.alpha", &wv_host, &device, NULL, 1, 1500,
                                IF_DRM_SESSION_TEMPORARY, IF_DRM_INIT_CENC,
                                pssh, pssh_len, message, sizeof(message),
                                &message_len, &message_type, &route, &eme_error);
    CHECK(eme == NULL && eme_error == IF_ERR_UNSUPPORTED);

    BranchMock china = {"com.huawei.wiseplay", IF_DRM_SCHEME_CENC | IF_DRM_SCHEME_CBCS,
                        IF_DRM_DECRYPT_RAW, 0, 0};
    IllcaDrmPlatformHost china_host = branch_host(&china);
    CHECK(if_drm_route("com.huawei.wiseplay", &china_host, 1, &route) == IF_OK);
    CHECK(route.route == IF_DRM_ROUTE_PLATFORM && route.fallback_route == IF_DRM_ROUTE_CORE);
    x_make_pssh("com.huawei.wiseplay", pssh, &pssh_len);
    eme = if_drm_eme_open("com.huawei.wiseplay", &china_host, &device, NULL, 1, 1500,
                                IF_DRM_SESSION_TEMPORARY, IF_DRM_INIT_CENC,
                                pssh, pssh_len, message, sizeof(message),
                                &message_len, &message_type, &route, &eme_error);
    CHECK(eme != NULL && if_drm_eme_route(eme) == IF_DRM_ROUTE_PLATFORM);
    CHECK(if_drm_eme_update(eme, (const uint8_t *)"license", 7) == IF_OK);
    memset(out, 0, sizeof(out));
    CHECK(if_drm_eme_decrypt(eme, KID, 16, iv16, 16, IF_DRM_SCHEME_CENC, 0, 0, ct, out, 64, subs, 2) == IF_OK);
    CHECK(memcmp(out, pt, 64) == 0 && china.decrypt_calls == 1);
    if_drm_eme_destroy(eme);

    china.fail_open = 1;
    eme = if_drm_eme_open("com.huawei.wiseplay", &china_host, &device, NULL, 0, 1500,
                                IF_DRM_SESSION_TEMPORARY, IF_DRM_INIT_CENC,
                                pssh, pssh_len, message, sizeof(message),
                                &message_len, &message_type, &route, &eme_error);
    CHECK(eme == NULL && eme_error == IF_ERR_UNSUPPORTED);

    IllcaDrmLicenseInfo info = base_info();
    uint8_t lic1[IF_DRM_LICENSE_LEN];
    CHECK(if_drm_license_issue(&device, &info, CONTENT_KEY, lic1) == IF_OK);
    eme = if_drm_eme_open("com.huawei.wiseplay", &china_host, &device, NULL, 1, 1500,
                                IF_DRM_SESSION_TEMPORARY, IF_DRM_INIT_CENC,
                                pssh, pssh_len, message, sizeof(message),
                                &message_len, &message_type, &route, &eme_error);
    CHECK(eme != NULL && if_drm_eme_route(eme) == IF_DRM_ROUTE_CORE);
    CHECK(route.route == IF_DRM_ROUTE_CORE && route.hdcp_max == 0);
    CHECK(if_drm_decrypt_plan(&route, IF_DRM_SCHEME_CENC, &plan) == IF_OK);
    CHECK(plan.plan == IF_DRM_PLAN_RAW_CORE && plan.can_read_plaintext == 1);
    IllcaDrmVerifyOptions eopts = base_opts();
    CHECK(if_drm_eme_set_verify_options(eme, &eopts) == IF_OK);
    CHECK(if_drm_eme_update(eme, lic1, sizeof(lic1)) == IF_OK);
    memset(out, 0, sizeof(out));
    CHECK(if_drm_eme_decrypt(eme, KID, 16, iv16, 16, IF_DRM_SCHEME_CENC, 0, 0, ct, out, 64, subs, 2) == IF_OK);
    CHECK(memcmp(out, pt, 64) == 0);
    if_drm_eme_destroy(eme);

    CHECK(if_drm_route("com.huawei.wiseplay", NULL, 0, &route) == IF_OK);
    CHECK(route.advertise == 0 && route.route == IF_DRM_ROUTE_NONE);
    CHECK(if_drm_route("com.huawei.wiseplay", NULL, 1, &route) == IF_OK);
    CHECK(route.advertise == 1 && route.route == IF_DRM_ROUTE_CORE && route.max_robustness == IF_DRM_ROBUSTNESS_SW);

    char kid_b64[64], key_b64[64];
    size_t kid_b64_len = 0, key_b64_len = 0;
    CHECK(if_drm_base64url_encode(KID, 16, kid_b64, sizeof(kid_b64) - 1, &kid_b64_len) == IF_OK);
    kid_b64[kid_b64_len] = 0;
    CHECK(if_drm_base64url_encode(CONTENT_KEY, 16, key_b64, sizeof(key_b64) - 1, &key_b64_len) == IF_OK);
    key_b64[key_b64_len] = 0;
    char init_keyids[256], jwk[512];
    snprintf(init_keyids, sizeof(init_keyids), "{\"kids\":[\"%s\"]}", kid_b64);
    snprintf(jwk, sizeof(jwk), "{\"keys\":[{\"kty\":\"oct\",\"kid\":\"%s\",\"k\":\"%s\"}],\"type\":\"temporary\"}", kid_b64, key_b64);
    eme = if_drm_eme_open("org.w3.clearkey", NULL, NULL, NULL, 0, 1500,
                                IF_DRM_SESSION_TEMPORARY, IF_DRM_INIT_KEYIDS,
                                (const uint8_t *)init_keyids, strlen(init_keyids),
                                message, sizeof(message), &message_len, &message_type, &route, &eme_error);
    CHECK(eme != NULL && eme_error == IF_OK);
    CHECK(route.route == IF_DRM_ROUTE_CORE && route.max_robustness == IF_DRM_ROBUSTNESS_SW);
    CHECK(if_drm_eme_decrypt(eme, KID, 16, iv16, 16, IF_DRM_SCHEME_CENC, 0, 0, ct, out, 64, subs, 2) == IF_DRM_ERR_NO_KEY);
    CHECK(if_drm_eme_update(eme, (const uint8_t *)jwk, strlen(jwk)) == IF_OK);
    uint8_t wrong_kid[16];
    memset(wrong_kid, 0x42, 16);
    CHECK(if_drm_eme_decrypt(eme, wrong_kid, 16, iv16, 16, IF_DRM_SCHEME_CENC, 0, 0, ct, out, 64, subs, 2) == IF_DRM_ERR_NO_KEY);
    memset(out, 0, sizeof(out));
    CHECK(if_drm_eme_decrypt(eme, KID, 16, iv16, 16, IF_DRM_SCHEME_CENC, 0, 0, ct, out, 64, subs, 2) == IF_OK);
    CHECK(memcmp(out, pt, 64) == 0);
    uint8_t cbcs_ct[64];
    CHECK(if_drm_cbcs_encrypt(CONTENT_KEY, iv16, 16, 1, 9, pt, cbcs_ct, 64, subs, 2) == IF_OK);
    memset(out, 0, sizeof(out));
    CHECK(if_drm_eme_decrypt(eme, KID, 16, iv16, 16, IF_DRM_SCHEME_CBCS, 1, 9, cbcs_ct, out, 64, subs, 2) == IF_OK);
    CHECK(memcmp(out, pt, 64) == 0);
    if_drm_eme_destroy(eme);
    if_drm_software_device_wipe(&sw);
}

int main(void) {
    uint8_t key[16], iv[16], pt[64], ct[64], out[64], expect[64];
    unhex("2b7e151628aed2a6abf7158809cf4f3c", key);
    unhex("f0f1f2f3f4f5f6f7f8f9fafbfcfdfeff", iv);
    unhex("6bc1bee22e409f96e93d7e117393172a", pt);
    unhex("874d6191b620e3261bef6864990db6ce", expect);
    CHECK(if_drm_cenc_crypt(key, iv, 16, pt, ct, 16, NULL, 0) == IF_OK);
    CHECK(memcmp(ct, expect, 16) == 0);
    CHECK(if_drm_cenc_crypt(key, iv, 16, ct, out, 16, NULL, 0) == IF_OK);
    CHECK(memcmp(out, pt, 16) == 0);
    unhex("000102030405060708090a0b0c0d0e0f", iv);
    unhex("7649abac8119b246cee98e9b12e9197d", expect);
    CHECK(if_drm_cbcs_encrypt(key, iv, 16, 0, 0, pt, ct, 16, NULL, 0) == IF_OK);
    CHECK(memcmp(ct, expect, 16) == 0);
    CHECK(if_drm_cbcs_decrypt(key, iv, 16, 0, 0, ct, out, 16, NULL, 0) == IF_OK);
    CHECK(memcmp(out, pt, 16) == 0);

    for (int i = 0; i < 64; i++) pt[i] = (uint8_t)(i * 7 + 3);
    IllcaDrmSubsample subs[2] = {{5, 27}, {4, 28}};
    uint8_t iv8[8] = {1,2,3,4,5,6,7,8};
    CHECK(if_drm_cenc_crypt(key, iv8, 8, pt, ct, 64, subs, 2) == IF_OK);
    CHECK(memcmp(ct, pt, 5) == 0);
    CHECK(memcmp(ct + 32, pt + 32, 4) == 0);
    CHECK(if_drm_cenc_crypt(key, iv8, 8, ct, out, 64, subs, 2) == IF_OK);
    CHECK(memcmp(out, pt, 64) == 0);
    CHECK(if_drm_cbcs_encrypt(key, iv, 16, 1, 1, pt, ct, 64, subs, 2) == IF_OK);
    CHECK(if_drm_cbcs_decrypt(key, iv, 16, 1, 1, ct, out, 64, subs, 2) == IF_OK);
    CHECK(memcmp(out, pt, 64) == 0);
    CHECK(if_drm_cbcs_encrypt(key, iv, 16, 1, 9, pt, ct, 64, NULL, 0) == IF_OK);
    CHECK(memcmp(ct + 16, pt + 16, 48) == 0);
    CHECK(if_drm_cbcs_decrypt(key, iv, 16, 1, 9, ct, out, 64, NULL, 0) == IF_OK);
    CHECK(memcmp(out, pt, 64) == 0);
    CHECK(if_drm_cenc_crypt(key, iv, 7, pt, ct, 16, NULL, 0) == IF_ERR_INVALID);
    IllcaDrmSubsample bad_subs[1] = {{10, 10}};
    CHECK(if_drm_cenc_crypt(key, iv, 16, pt, ct, 64, bad_subs, 1) == IF_ERR_INVALID);

    uint8_t wrapped[24], unwrapped[16];
    unhex("000102030405060708090a0b0c0d0e0f", key);
    uint8_t wrap_key[16];
    unhex("00112233445566778899aabbccddeeff", wrap_key);
    unhex("1fa68b0a8112b447aef34bd8fb5a7b829d3e862371d2cfe5", expect);
    CHECK(if_drm_key_wrap(key, wrap_key, wrapped) == IF_OK);
    CHECK(memcmp(wrapped, expect, 24) == 0);
    CHECK(if_drm_key_unwrap(key, wrapped, unwrapped) == IF_OK);
    CHECK(memcmp(unwrapped, wrap_key, 16) == 0);
    key[0] ^= 1;
    CHECK(if_drm_key_unwrap(key, wrapped, unwrapped) == IF_DRM_ERR_UNWRAP);

    CHECK(if_drm_key_system_count() == 7);
    const IllcaDrmKeySystem *ck = if_drm_key_system_find("org.w3.clearkey");
    CHECK(ck != NULL && ck->route_kind == IF_DRM_ROUTE_CORE);
    CHECK(if_drm_key_system_find("com.wiseplay.drm") != NULL);
    CHECK(if_drm_key_system_find("com.apple.fps.1_0") != NULL);
    CHECK(if_drm_key_system_find("com.example.unknown") == NULL);
    const IllcaDrmKeySystem *wv = if_drm_key_system_find("com.widevine.alpha");
    CHECK(wv != NULL && if_drm_key_system_find_by_system_id(wv->system_id) == wv);
    CHECK(if_drm_key_system_supports("org.w3.clearkey", IF_DRM_SCHEME_CENC, IF_DRM_SESSION_TEMPORARY, 1) == IF_OK);
    CHECK(if_drm_key_system_supports("org.w3.clearkey", IF_DRM_SCHEME_CENC, IF_DRM_SESSION_PERSISTENT_LICENSE, 1) == IF_ERR_UNSUPPORTED);
    CHECK(if_drm_key_system_supports("com.apple.fps", IF_DRM_SCHEME_CENC, IF_DRM_SESSION_TEMPORARY, 1) == IF_ERR_UNSUPPORTED);
    CHECK(if_drm_core_new("com.widevine.alpha", NULL, NULL, 0) == NULL);

    IllcaDrmSoftwareDevice sw;
    IllcaDrmDevice device;
    if_drm_software_device_init(&sw, KEK, ISSUER, DEVICE_ID, &device);
    IllcaDrmLicenseInfo info = base_info();
    uint8_t license[IF_DRM_LICENSE_LEN];
    CHECK(if_drm_license_issue(&device, &info, CONTENT_KEY, license) == IF_OK);
    CHECK(memcmp(license, "ADL1", 4) == 0);
    IllcaDrmVerifyOptions opts = base_opts();
    IllcaDrmLicenseInfo got;
    uint8_t got_key[16];
    CHECK(if_drm_license_verify(&device, license, sizeof(license), &opts, &got, got_key) == IF_OK);
    CHECK(memcmp(got.kid, KID, 16) == 0 && memcmp(got_key, CONTENT_KEY, 16) == 0);
    CHECK(got.expires == 2000 && got.scheme == IF_DRM_SCHEME_CENC);

    uint8_t bdl[IF_DRM_LICENSE_LEN];
    memcpy(bdl, license, sizeof(bdl));
    memcpy(bdl, "BDL1", 4);
    CHECK(device.sign(device.ctx, bdl, 124, bdl + 124) == IF_OK);
    CHECK(if_drm_license_verify(&device, bdl, sizeof(bdl), &opts, NULL, got_key) == IF_OK);
    CHECK(memcmp(got_key, CONTENT_KEY, 16) == 0);

    uint8_t tampered[IF_DRM_LICENSE_LEN];
    memcpy(tampered, license, sizeof(tampered));
    tampered[90] ^= 1;
    CHECK(if_drm_license_verify(&device, tampered, sizeof(tampered), &opts, NULL, NULL) == IF_DRM_ERR_SIGNATURE);
    opts.now = 999;
    CHECK(if_drm_license_verify(&device, license, sizeof(license), &opts, NULL, NULL) == IF_DRM_ERR_NOT_YET_VALID);
    opts.now = 2000;
    CHECK(if_drm_license_verify(&device, license, sizeof(license), &opts, NULL, NULL) == IF_DRM_ERR_EXPIRED);
    opts = base_opts();
    uint8_t revoked_license[1][16];
    memset(revoked_license[0], 0x51, 16);
    opts.revoked_license_ids = revoked_license;
    opts.revoked_license_count = 1;
    CHECK(if_drm_license_verify(&device, license, sizeof(license), &opts, NULL, NULL) == IF_DRM_ERR_REVOKED);
    opts = base_opts();
    uint8_t revoked_kid[1][16];
    memcpy(revoked_kid[0], KID, 16);
    opts.revoked_kids = revoked_kid;
    opts.revoked_kid_count = 1;
    CHECK(if_drm_license_verify(&device, license, sizeof(license), &opts, NULL, NULL) == IF_DRM_ERR_REVOKED);
    opts = base_opts();
    opts.require_policy_flags = IF_DRM_POLICY_HDCP_REQUIRED;
    CHECK(if_drm_license_verify(&device, license, sizeof(license), &opts, NULL, NULL) == IF_DRM_ERR_POLICY);
    opts = base_opts();
    opts.width = 3840;
    CHECK(if_drm_license_verify(&device, license, sizeof(license), &opts, NULL, NULL) == IF_DRM_ERR_POLICY);

    IllcaDrmLicenseInfo hdcp_info = base_info();
    hdcp_info.policy_flags |= IF_DRM_POLICY_HDCP_REQUIRED | IF_DRM_POLICY_OUTPUT_PROTECTION;
    uint8_t hdcp_license[IF_DRM_LICENSE_LEN];
    CHECK(if_drm_license_issue(&device, &hdcp_info, CONTENT_KEY, hdcp_license) == IF_OK);
    opts = base_opts();
    CHECK(if_drm_license_verify(&device, hdcp_license, sizeof(hdcp_license), &opts, NULL, NULL) == IF_DRM_ERR_POLICY);
    opts.hdcp_active = 1;
    opts.output_protected = 1;
    CHECK(if_drm_license_verify(&device, hdcp_license, sizeof(hdcp_license), &opts, NULL, NULL) == IF_OK);

    uint8_t other_id[16];
    memset(other_id, 0x99, 16);
    IllcaDrmSoftwareDevice sw_other;
    IllcaDrmDevice device_other;
    if_drm_software_device_init(&sw_other, KEK, ISSUER, other_id, &device_other);
    opts = base_opts();
    CHECK(if_drm_license_verify(&device_other, license, sizeof(license), &opts, NULL, NULL) == IF_DRM_ERR_DEVICE);
    uint8_t wrong_kek[16];
    memcpy(wrong_kek, KEK, 16);
    wrong_kek[0] ^= 0xff;
    IllcaDrmSoftwareDevice sw_wrong;
    IllcaDrmDevice device_wrong;
    if_drm_software_device_init(&sw_wrong, wrong_kek, ISSUER, DEVICE_ID, &device_wrong);
    CHECK(if_drm_license_verify(&device_wrong, license, sizeof(license), &opts, NULL, got_key) == IF_DRM_ERR_UNWRAP);
    uint8_t wrong_issuer[32];
    memcpy(wrong_issuer, ISSUER, 32);
    wrong_issuer[0] ^= 0xff;
    IllcaDrmSoftwareDevice sw_sig;
    IllcaDrmDevice device_sig;
    if_drm_software_device_init(&sw_sig, KEK, wrong_issuer, DEVICE_ID, &device_sig);
    CHECK(if_drm_license_verify(&device_sig, license, sizeof(license), &opts, NULL, NULL) == IF_DRM_ERR_SIGNATURE);

    char kid_b64[64], key_b64[64];
    size_t kid_b64_len = 0, key_b64_len = 0;
    CHECK(if_drm_base64url_encode(KID, 16, kid_b64, sizeof(kid_b64) - 1, &kid_b64_len) == IF_OK);
    kid_b64[kid_b64_len] = 0;
    CHECK(if_drm_base64url_encode(CONTENT_KEY, 16, key_b64, sizeof(key_b64) - 1, &key_b64_len) == IF_OK);
    key_b64[key_b64_len] = 0;
    char jwk[512];
    snprintf(jwk, sizeof(jwk), "{\"keys\":[{\"kty\":\"oct\",\"kid\":\"%s\",\"k\":\"%s\"}],\"type\":\"temporary\"}", kid_b64, key_b64);
    IllcaDrmClearKey parsed[4];
    size_t parsed_count = 0;
    CHECK(if_drm_clearkey_parse(jwk, strlen(jwk), parsed, 4, &parsed_count) == IF_OK);
    CHECK(parsed_count == 1 && memcmp(parsed[0].kid, KID, 16) == 0 && memcmp(parsed[0].key, CONTENT_KEY, 16) == 0);
    CHECK(if_drm_clearkey_parse("{\"keys\":[]}", 11, parsed, 4, &parsed_count) == IF_DRM_ERR_FORMAT);

    IllcaDrmHost host;
    memset(&host, 0, sizeof(host));
    host.on_session_message = on_msg;
    host.on_keys_change = on_keys;
    IllcaDrmCore *core = if_drm_core_new("org.w3.clearkey", &host, NULL, 1500);
    CHECK(core != NULL);
    char init_keyids[256];
    snprintf(init_keyids, sizeof(init_keyids), "{\"kids\":[\"%s\"]}", kid_b64);
    char session_id[IF_DRM_SESSION_ID_LEN];
    uint8_t message[1024];
    size_t message_len = 0;
    int message_type = -1;
    CHECK(if_drm_core_create_session(core, IF_DRM_SESSION_TEMPORARY, IF_DRM_INIT_KEYIDS,
                                           (const uint8_t *)init_keyids, strlen(init_keyids),
                                           session_id, sizeof(session_id), message, sizeof(message),
                                           &message_len, &message_type) == IF_OK);
    message[message_len] = 0;
    CHECK(strstr((char *)message, kid_b64) != NULL);
    CHECK(host_messages == 1);
    int status = -1;
    uint64_t expires = 99;
    CHECK(if_drm_core_key_status(core, session_id, KID, 16, &status, &expires) == IF_OK);
    CHECK(status == IF_DRM_KEY_STATUS_PENDING);
    CHECK(if_drm_core_update_session(core, session_id, (const uint8_t *)jwk, strlen(jwk)) == IF_OK);
    CHECK(host_keys >= 1);
    CHECK(if_drm_core_key_status(core, session_id, KID, 16, &status, &expires) == IF_OK);
    CHECK(status == IF_DRM_KEY_USABLE && expires == 0);
    for (int i = 0; i < 32; i++) pt[i] = (uint8_t)(i + 1);
    CHECK(if_drm_cenc_crypt(CONTENT_KEY, iv8, 8, pt, ct, 32, NULL, 0) == IF_OK);
    CHECK(if_drm_core_decrypt(core, session_id, KID, 16, iv8, 8, IF_DRM_SCHEME_CENC,
                                    0, 0, ct, out, 32, NULL, 0) == IF_OK);
    CHECK(memcmp(out, pt, 32) == 0);
    CHECK(if_drm_core_close_session(core, session_id) == IF_OK);
    CHECK(if_drm_core_decrypt(core, session_id, KID, 16, iv8, 8, IF_DRM_SCHEME_CENC,
                                    0, 0, ct, out, 32, NULL, 0) == IF_DRM_ERR_NO_KEY);
    if_drm_core_destroy(core);

    const IllcaDrmKeySystem *if_ks = if_drm_key_system_find("app.kyrokageame.illca.drm");
    CHECK(if_ks != NULL);
    uint8_t pssh[8 + 4 + 16 + 4 + 16 + 4 + 4];
    size_t pssh_len = sizeof(pssh);
    memset(pssh, 0, sizeof(pssh));
    pssh[3] = (uint8_t)pssh_len;
    memcpy(pssh + 4, "pssh", 4);
    pssh[8] = 1;
    memcpy(pssh + 12, if_ks->system_id, 16);
    pssh[31] = 1;
    memcpy(pssh + 32, KID, 16);
    pssh[51] = 4;
    memcpy(pssh + 52, "data", 4);
    IllcaDrmPssh parsed_pssh;
    CHECK(if_drm_pssh_parse(pssh, pssh_len, &parsed_pssh) == IF_OK);
    CHECK(parsed_pssh.version == 1 && parsed_pssh.kid_count == 1 && memcmp(parsed_pssh.kids[0], KID, 16) == 0);
    CHECK(parsed_pssh.data_len == 4);

    IllcaDrmCore *acore = if_drm_core_new("app.kyrokageame.illca.drm", NULL, &device, 1500);
    CHECK(acore != NULL);
    IllcaDrmVerifyOptions vopts = base_opts();
    CHECK(if_drm_core_set_verify_options(acore, &vopts) == IF_OK);
    CHECK(if_drm_core_create_session(acore, IF_DRM_SESSION_TEMPORARY, IF_DRM_INIT_CENC,
                                           pssh, pssh_len, session_id, sizeof(session_id),
                                           message, sizeof(message), &message_len, &message_type) == IF_OK);
    CHECK(message_len > 5 && memcmp(message, "ADR1", 4) == 0 && message[4] == 1);
    IllcaDrmLicenseInfo cbcs_info = base_info();
    cbcs_info.scheme = IF_DRM_SCHEME_CBCS;
    uint8_t cbcs_license[IF_DRM_LICENSE_LEN];
    CHECK(if_drm_license_issue(&device, &cbcs_info, CONTENT_KEY, cbcs_license) == IF_OK);
    CHECK(if_drm_core_update_session(acore, session_id, cbcs_license, sizeof(cbcs_license)) == IF_OK);
    for (int i = 0; i < 64; i++) pt[i] = (uint8_t)(255 - i);
    CHECK(if_drm_cbcs_encrypt(CONTENT_KEY, iv, 16, 1, 9, pt, ct, 64, NULL, 0) == IF_OK);
    CHECK(if_drm_core_decrypt(acore, session_id, KID, 16, iv, 16, IF_DRM_SCHEME_CBCS,
                                    1, 9, ct, out, 64, NULL, 0) == IF_OK);
    CHECK(memcmp(out, pt, 64) == 0);
    CHECK(if_drm_core_decrypt(acore, session_id, KID, 16, iv8, 8, IF_DRM_SCHEME_CENC,
                                    0, 0, ct, out, 32, NULL, 0) == IF_ERR_UNSUPPORTED);
    if_drm_core_set_time(acore, 2000);
    CHECK(if_drm_core_decrypt(acore, session_id, KID, 16, iv, 16, IF_DRM_SCHEME_CBCS,
                                    1, 9, ct, out, 64, NULL, 0) == IF_DRM_ERR_EXPIRED);
    CHECK(if_drm_core_key_status(acore, session_id, KID, 16, &status, &expires) == IF_OK);
    CHECK(status == IF_DRM_KEY_EXPIRED && expires == 2000);
    if_drm_core_destroy(acore);

    IllcaDrmRoute route;
    CHECK(if_drm_route("org.w3.clearkey", NULL, 0, &route) == IF_OK);
    CHECK(route.route == IF_DRM_ROUTE_CORE && route.advertise == 1);
    CHECK(if_drm_route("com.widevine.alpha", NULL, 0, &route) == IF_OK);
    CHECK(route.route == IF_DRM_ROUTE_NONE && route.advertise == 0);
    CHECK(if_drm_route("com.microsoft.playready", NULL, 0, &route) == IF_OK);
    CHECK(route.route == IF_DRM_ROUTE_NONE && route.advertise == 0);
    CHECK(if_drm_route("com.apple.fps", NULL, 0, &route) == IF_OK);
    CHECK(route.route == IF_DRM_ROUTE_NONE && route.advertise == 0);
    CHECK(if_drm_route("com.huawei.wiseplay", NULL, 0, &route) == IF_OK);
    CHECK(route.route == IF_DRM_ROUTE_NONE && route.advertise == 0);
    CHECK(if_drm_route("com.huawei.wiseplay", NULL, 1, &route) == IF_OK);
    CHECK(route.route == IF_DRM_ROUTE_CORE && route.advertise == 1 && route.max_robustness == 1);

    int fail_open = 0;
    IllcaDrmPlatformHost platform;
    memset(&platform, 0, sizeof(platform));
    platform.ctx = &fail_open;
    platform.name = "mock-platform";
    platform.probe = mock_probe;
    platform.open_session = mock_open;
    platform.update_session = mock_update;
    platform.close_session = mock_close;
    platform.remove_session = mock_close;
    platform.decrypt = mock_decrypt;
    platform.key_status = mock_status;
    CHECK(if_drm_route("com.widevine.alpha", &platform, 0, &route) == IF_OK);
    CHECK(route.route == IF_DRM_ROUTE_PLATFORM && route.advertise == 1);
    CHECK(route.max_robustness == IF_DRM_ROBUSTNESS_HW_ALL);
    CHECK(route.decrypt_mode == IF_DRM_DECRYPT_SECURE_DECODE_ONLY);
    CHECK(if_drm_route("com.microsoft.playready", &platform, 0, &route) == IF_OK);
    CHECK(route.route == IF_DRM_ROUTE_NONE && route.advertise == 0);

    int eme_error = 0;
    IllcaDrmEme *eme = if_drm_eme_open("com.widevine.alpha", &platform, NULL, NULL, 0, 1500,
                                                IF_DRM_SESSION_TEMPORARY, IF_DRM_INIT_CENC,
                                                pssh, pssh_len, message, sizeof(message),
                                                &message_len, &message_type, &route, &eme_error);
    CHECK(eme != NULL && eme_error == IF_OK);
    CHECK(if_drm_eme_route(eme) == IF_DRM_ROUTE_PLATFORM);
    CHECK(message_len == 4 && memcmp(message, "MOCK", 4) == 0);
    CHECK(if_drm_eme_update(eme, (const uint8_t *)"license", 7) == IF_OK);
    CHECK(if_drm_eme_key_status(eme, KID, 16, &status, &expires) == IF_OK);
    CHECK(status == IF_DRM_KEY_USABLE);
    CHECK(if_drm_eme_decrypt(eme, KID, 16, iv, 16, IF_DRM_SCHEME_CBCS, 1, 9,
                                   ct, out, 64, NULL, 0) == IF_ERR_UNSUPPORTED);
    CHECK(if_drm_eme_close(eme) == IF_OK);
    if_drm_eme_destroy(eme);

    eme = if_drm_eme_open("com.microsoft.playready", NULL, NULL, NULL, 0, 1500,
                                IF_DRM_SESSION_TEMPORARY, IF_DRM_INIT_CENC,
                                pssh, pssh_len, message, sizeof(message),
                                &message_len, &message_type, &route, &eme_error);
    CHECK(eme == NULL && eme_error == IF_DRM_ERR_NO_ROUTE);
    CHECK(route.advertise == 0);

    fail_open = 1;
    eme = if_drm_eme_open("com.widevine.alpha", &platform, NULL, NULL, 0, 1500,
                                IF_DRM_SESSION_TEMPORARY, IF_DRM_INIT_CENC,
                                pssh, pssh_len, message, sizeof(message),
                                &message_len, &message_type, &route, &eme_error);
    CHECK(eme == NULL && eme_error == IF_ERR_UNSUPPORTED);

    const IllcaDrmKeySystem *wise = if_drm_key_system_find("com.huawei.wiseplay");
    memcpy(pssh + 12, wise->system_id, 16);
    eme = if_drm_eme_open("com.huawei.wiseplay", &platform, &device, NULL, 1, 1500,
                                IF_DRM_SESSION_TEMPORARY, IF_DRM_INIT_CENC,
                                pssh, pssh_len, message, sizeof(message),
                                &message_len, &message_type, &route, &eme_error);
    CHECK(eme != NULL);
    CHECK(if_drm_eme_route(eme) == IF_DRM_ROUTE_CORE);
    CHECK(route.route == IF_DRM_ROUTE_CORE);
    CHECK(message_len > 4 && memcmp(message, "ADR1", 4) == 0);
    IllcaDrmVerifyOptions eopts = base_opts();
    CHECK(if_drm_eme_set_verify_options(eme, &eopts) == IF_OK);
    CHECK(if_drm_eme_update(eme, license, sizeof(license)) == IF_OK);
    CHECK(if_drm_cenc_crypt(CONTENT_KEY, iv8, 8, pt, ct, 32, NULL, 0) == IF_OK);
    CHECK(if_drm_eme_decrypt(eme, KID, 16, iv8, 8, IF_DRM_SCHEME_CENC, 0, 0,
                                   ct, out, 32, NULL, 0) == IF_OK);
    CHECK(memcmp(out, pt, 32) == 0);
    if_drm_eme_destroy(eme);

    const IllcaDrmPlatformDescriptor *desc = if_drm_platform_descriptor();
    CHECK(desc != NULL && desc->os_name != NULL && desc->mechanism != NULL && desc->keystore != NULL);
    CHECK(strcmp(desc->widevine_uuid, "edef8ba9-79d6-4ace-a3c8-27dcd51d21ed") == 0);
    printf("platform descriptor: %s / %s\n", desc->os_name, desc->mechanism);

    extra_route_tests();
    v2_and_mse_tests();
    v3_and_trust_tests();
    eme_branch_tests();
    if_drm_software_device_wipe(&sw);
    printf("test_drm: %d checks, %d failures\n", checks, failures);
    return failures == 0 ? 0 : 1;
}
