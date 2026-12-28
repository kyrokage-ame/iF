#ifndef IF_TLS_H
#define IF_TLS_H

#include <stddef.h>
#include <stdint.h>
#include <stdbool.h>
#include <sys/types.h>

#ifdef __cplusplus
extern "C" {
#endif

#define IF_ERR_CRYPTO (-9)
#define IF_ERR_TLS (-10)
#define IF_ERR_CERT (-11)
#define IF_ERR_ALERT (-12)

typedef enum {
    IF_HASH_SHA256 = 0,
    IF_HASH_SHA384 = 1,
    IF_HASH_SHA512 = 2
} IllcaHashAlg;

typedef enum {
    IF_AEAD_AES128_GCM = 0,
    IF_AEAD_AES256_GCM = 1,
    IF_AEAD_CHACHA20_POLY1305 = 2
} IllcaAeadKind;

typedef enum {
    IF_CURVE_P256 = 0,
    IF_CURVE_P384 = 1,
    IF_CURVE_P521 = 2
} IllcaCurve;

int if_sha256(const uint8_t *data, size_t len, uint8_t out[32]);
int if_sha384(const uint8_t *data, size_t len, uint8_t out[48]);
int if_sha512(const uint8_t *data, size_t len, uint8_t out[64]);
int if_hash(int alg, const uint8_t *data, size_t len, uint8_t *out);
int if_hmac(int alg, const uint8_t *key, size_t key_len, const uint8_t *data, size_t data_len, uint8_t *out);
int if_hkdf_extract(int alg, const uint8_t *salt, size_t salt_len, const uint8_t *ikm, size_t ikm_len, uint8_t *out);
int if_hkdf_expand(int alg, const uint8_t *prk, const uint8_t *info, size_t info_len, uint8_t *out, size_t out_len);
int if_hkdf(int alg, const uint8_t *salt, size_t salt_len, const uint8_t *ikm, size_t ikm_len, const uint8_t *info, size_t info_len, uint8_t *out, size_t out_len);
int if_chacha20_poly1305_seal(const uint8_t key[32], const uint8_t nonce[12], const uint8_t *aad, size_t aad_len, const uint8_t *plain, size_t len, uint8_t *out);
int if_chacha20_poly1305_open(const uint8_t key[32], const uint8_t nonce[12], const uint8_t *aad, size_t aad_len, const uint8_t *ct, size_t len, uint8_t *out);
int if_aes_gcm_seal(const uint8_t *key, size_t key_len, const uint8_t nonce[12], const uint8_t *aad, size_t aad_len, const uint8_t *plain, size_t len, uint8_t *out);
int if_aes_gcm_open(const uint8_t *key, size_t key_len, const uint8_t nonce[12], const uint8_t *aad, size_t aad_len, const uint8_t *ct, size_t len, uint8_t *out);
int if_x25519(const uint8_t priv[32], const uint8_t pubkey[32], uint8_t out[32]);
int if_x25519_base(const uint8_t priv[32], uint8_t out[32]);
int if_ecdsa_verify(int curve, const uint8_t *pubkey, size_t pubkey_len, const uint8_t *digest, size_t digest_len, const uint8_t *sig_der, size_t sig_len);
int if_ecdsa_p256_verify(const uint8_t *pubkey, size_t pubkey_len, const uint8_t *digest, size_t digest_len, const uint8_t *sig_der, size_t sig_len);
int if_rsa_pkcs1_verify(int alg, const uint8_t *n, size_t n_len, const uint8_t *e, size_t e_len, const uint8_t *digest, size_t digest_len, const uint8_t *sig, size_t sig_len);
int if_rsa_pss_verify(int alg, int mgf_alg, int salt_len, const uint8_t *n, size_t n_len, const uint8_t *e, size_t e_len, const uint8_t *digest, size_t digest_len, const uint8_t *sig, size_t sig_len);
bool if_ct_equal(const uint8_t *a, const uint8_t *b, size_t len);
int if_random_bytes(uint8_t *out, size_t len);
void if_secure_zero(uint8_t *p, size_t len);

typedef struct IllcaTlsConn IllcaTlsConn;

#define IF_TLS_INSECURE_SKIP_VERIFY 1u

typedef struct {
    const char *hostname;
    const char *alpn;
    const uint8_t *ca_der;
    size_t ca_der_len;
    const uint8_t *ca_pem;
    size_t ca_pem_len;
    int64_t now_unix;
    int timeout_ms;
    uint32_t flags;
} IllcaTlsOptions;

int if_tls_connect(const char *host, int port, const IllcaTlsOptions *opts, IllcaTlsConn **out, char *err, size_t errcap);
int if_tls_connect_fd(int fd, const IllcaTlsOptions *opts, IllcaTlsConn **out, char *err, size_t errcap);
ssize_t if_tls_read(IllcaTlsConn *conn, uint8_t *buf, size_t cap);
ssize_t if_tls_write(IllcaTlsConn *conn, const uint8_t *buf, size_t len);
void if_tls_close(IllcaTlsConn *conn);
void if_tls_free(IllcaTlsConn *conn);
int if_tls_cipher_suite(const IllcaTlsConn *conn);
int if_tls_version(const IllcaTlsConn *conn);
const char *if_tls_alpn(const IllcaTlsConn *conn);
const char *if_tls_peer_name(const IllcaTlsConn *conn);

int if_x509_verify(const uint8_t *chain_der, size_t chain_len, const uint8_t *anchors_der, size_t anchors_len, const char *hostname, int64_t now_unix, char *err, size_t errcap);
int if_x509_verify_pem(const uint8_t *chain_pem, size_t chain_len, const uint8_t *anchors_pem, size_t anchors_len, const char *hostname, int64_t now_unix, char *err, size_t errcap);
bool if_x509_hostname_matches(const char *pattern, const char *hostname);

int if_tls_record_seal(int kind, const uint8_t *key, const uint8_t iv[12], uint64_t seq, int content_type, const uint8_t *plain, size_t len, uint8_t *out, size_t *out_len);
int if_tls_record_open(int kind, const uint8_t *key, const uint8_t iv[12], uint64_t seq, const uint8_t *record, size_t record_len, uint8_t *out, size_t *out_len, int *out_type);
int if_tls_expand_label(int alg, const uint8_t *secret, const char *label, const uint8_t *context, size_t context_len, uint8_t *out, size_t out_len);
int if_tls_derive_secret(int alg, const uint8_t *secret, const char *label, const uint8_t *transcript_hash, uint8_t *out);
int if_tls_finished_verify_data(int alg, const uint8_t *traffic_secret, const uint8_t *transcript_hash, uint8_t *out);
int if_tls_traffic_keys(int alg, int kind, const uint8_t *traffic_secret, uint8_t *key_out, uint8_t iv_out[12]);

#ifdef __cplusplus
}
#endif
#endif
