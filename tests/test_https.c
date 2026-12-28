#define _POSIX_C_SOURCE 200809L
#include "illca.h"
#include "if_tls.h"
#include <arpa/inet.h>
#include <fcntl.h>
#include <netinet/in.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

static int checks = 0;
static int failures = 0;

#define CHECK(cond) do { \
    checks++; \
    if (!(cond)) { \
        failures++; \
        printf("FAIL %s:%d: %s\n", __FILE__, __LINE__, #cond); \
    } \
} while (0)

static char g_dir[256];
static int g_port_counter = 0;

static int next_port(void) {
    int port = 24000 + (int)(getpid() % 4000) + g_port_counter * 13;
    g_port_counter++;
    return port;
}

static bool contains(const char *haystack, const char *needle) {
    return haystack && needle && strstr(haystack, needle) != NULL;
}

static void join_path(char *out, size_t cap, const char *name) {
    snprintf(out, cap, "%s/%s", g_dir, name);
}

static bool write_text_file(const char *path, const char *text) {
    FILE *f = fopen(path, "w");
    if (!f) return false;
    fputs(text, f);
    fclose(f);
    return true;
}

static bool run_cmd(const char *cmd) {
    return system(cmd) == 0;
}

static void sleep_ms(int ms) {
    struct timespec ts;
    ts.tv_sec = ms / 1000;
    ts.tv_nsec = (long)(ms % 1000) * 1000000L;
    nanosleep(&ts, NULL);
}

static void stop_server(pid_t pid) {
    if (pid <= 0) return;
    kill(pid, SIGTERM);
    for (int i = 0; i < 20; i++) {
        int status = 0;
        if (waitpid(pid, &status, WNOHANG) == pid) return;
        sleep_ms(50);
    }
    kill(pid, SIGKILL);
    int status = 0;
    waitpid(pid, &status, 0);
}

static pid_t start_http_server(int port, const char *response1, const char *response2) {
    pid_t pid = fork();
    if (pid == 0) {
        int listener = socket(AF_INET, SOCK_STREAM, 0);
        if (listener < 0) _exit(1);
        int reuse = 1;
        setsockopt(listener, SOL_SOCKET, SO_REUSEADDR, &reuse, sizeof(reuse));
        struct sockaddr_in addr;
        memset(&addr, 0, sizeof(addr));
        addr.sin_family = AF_INET;
        addr.sin_addr.s_addr = htonl(0x7f000001);
        addr.sin_port = htons((unsigned short)port);
        if (bind(listener, (struct sockaddr *)&addr, sizeof(addr)) != 0) _exit(1);
        if (listen(listener, 4) != 0) _exit(1);
        const char *responses[2];
        responses[0] = response1;
        responses[1] = response2;
        int count = response2 ? 2 : 1;
        for (int i = 0; i < count; i++) {
            int conn = accept(listener, NULL, NULL);
            if (conn < 0) _exit(1);
            char request[8192];
            size_t used = 0;
            while (used + 1 < sizeof(request)) {
                ssize_t n = recv(conn, request + used, sizeof(request) - used - 1, 0);
                if (n <= 0) break;
                used += (size_t)n;
                request[used] = '\0';
                if (strstr(request, "\r\n\r\n")) break;
            }
            const char *response = responses[i];
            size_t len = strlen(response);
            size_t sent = 0;
            while (sent < len) {
                ssize_t n = send(conn, response + sent, len - sent, 0);
                if (n <= 0) break;
                sent += (size_t)n;
            }
            close(conn);
        }
        close(listener);
        _exit(0);
    }
    sleep_ms(150);
    return pid;
}

static pid_t start_https_server(const char *cert_name, const char *key_name, int naccept, int port, const char *stdin_response) {
    char cert[512];
    char key[512];
    join_path(cert, sizeof(cert), cert_name);
    join_path(key, sizeof(key), key_name);
    int pipe_fds[2] = {-1, -1};
    if (stdin_response && pipe(pipe_fds) != 0) return -1;
    pid_t pid = fork();
    if (pid == 0) {
        int devnull = open("/dev/null", O_WRONLY);
        if (devnull >= 0) {
            dup2(devnull, 1);
            dup2(devnull, 2);
        }
        if (stdin_response) {
            dup2(pipe_fds[0], 0);
            close(pipe_fds[0]);
            close(pipe_fds[1]);
        }
        char port_str[16];
        char naccept_str[16];
        snprintf(port_str, sizeof(port_str), "%d", port);
        snprintf(naccept_str, sizeof(naccept_str), "%d", naccept);
        if (stdin_response) {
            execlp("openssl", "openssl", "s_server", "-accept", port_str, "-cert", cert, "-key", key, "-naccept", naccept_str, "-tls1_3", "-alpn", "http/1.1", (char *)NULL);
        } else {
            execlp("openssl", "openssl", "s_server", "-accept", port_str, "-cert", cert, "-key", key, "-www", "-naccept", naccept_str, "-tls1_3", "-alpn", "http/1.1", (char *)NULL);
        }
        _exit(127);
    }
    if (stdin_response) {
        close(pipe_fds[0]);
        size_t len = strlen(stdin_response);
        size_t sent = 0;
        while (sent < len) {
            ssize_t n = write(pipe_fds[1], stdin_response + sent, len - sent);
            if (n <= 0) break;
            sent += (size_t)n;
        }
        close(pipe_fds[1]);
    }
    sleep_ms(350);
    return pid;
}

static int do_get(const char *url, IllcaHttpResponse *response, char *err, size_t errcap) {
    memset(response, 0, sizeof(*response));
    err[0] = '\0';
    return if_http_get(url, 5, response, err, errcap);
}

static void test_ca_configuration(void) {
    IllcaHttpResponse response;
    char err[512];
    unsetenv("IF_CA_FILE");
    CHECK(if_http_set_ca_file(NULL) == IF_OK);
    CHECK(if_http_ca_file() == NULL);
    CHECK(if_http_set_ca_file("") == IF_ERR_INVALID);
    CHECK(if_http_set_ca_file("/nonexistent/illca-test-ca.pem") == IF_OK);
    CHECK(if_http_ca_file() != NULL);
    CHECK(strcmp(if_http_ca_file(), "/nonexistent/illca-test-ca.pem") == 0);
    int rc = do_get("https://localhost:1/", &response, err, sizeof(err));
    CHECK(rc == IF_ERR_IO);
    CHECK(contains(err, "CA file"));
    if_http_response_free(&response);
    CHECK(if_http_set_ca_file(NULL) == IF_OK);
    CHECK(if_http_ca_file() == NULL);
    char empty_path[] = "/tmp/if_https_empty_XXXXXX";
    int fd = mkstemp(empty_path);
    CHECK(fd >= 0);
    if (fd >= 0) {
        close(fd);
        CHECK(if_http_set_ca_file(empty_path) == IF_OK);
        rc = do_get("https://localhost:1/", &response, err, sizeof(err));
        CHECK(rc == IF_ERR_CERT);
        CHECK(contains(err, "no certificates"));
        if_http_response_free(&response);
        CHECK(if_http_set_ca_file(NULL) == IF_OK);
        unlink(empty_path);
    }
    setenv("IF_CA_FILE", "/nonexistent/illca-env-ca.pem", 1);
    rc = do_get("https://localhost:1/", &response, err, sizeof(err));
    CHECK(rc == IF_ERR_IO);
    CHECK(contains(err, "illca-env-ca.pem"));
    if_http_response_free(&response);
    unsetenv("IF_CA_FILE");
    rc = do_get("ftp://127.0.0.1/", &response, err, sizeof(err));
    CHECK(rc == IF_ERR_UNSUPPORTED);
    if_http_response_free(&response);
}

static void test_plain_http(void) {
    IllcaHttpResponse response;
    char err[512];
    char url[256];
    int port = next_port();
    pid_t pid = start_http_server(port, "HTTP/1.1 200 OK\r\nContent-Type: text/plain\r\nContent-Length: 10\r\nConnection: close\r\n\r\nhello-http", NULL);
    CHECK(pid > 0);
    snprintf(url, sizeof(url), "http://127.0.0.1:%d/plain", port);
    int rc = do_get(url, &response, err, sizeof(err));
    if (rc != IF_OK) printf("plain http failed rc=%d err=%s\n", rc, err);
    CHECK(rc == IF_OK);
    CHECK(response.status == 200);
    CHECK(response.body.len == 10);
    CHECK(contains(if_buf_cstr(&response.body), "hello-http"));
    CHECK(contains(response.final_url, "/plain"));
    CHECK(contains(if_http_header(&response, "content-type"), "text/plain"));
    if_http_response_free(&response);
    stop_server(pid);
    port = next_port();
    pid = start_http_server(port, "HTTP/1.1 302 Found\r\nLocation: /final\r\nContent-Length: 0\r\nConnection: close\r\n\r\n", "HTTP/1.1 200 OK\r\nContent-Length: 6\r\nConnection: close\r\n\r\nlanded");
    CHECK(pid > 0);
    snprintf(url, sizeof(url), "http://127.0.0.1:%d/start", port);
    rc = do_get(url, &response, err, sizeof(err));
    if (rc != IF_OK) printf("plain http redirect failed rc=%d err=%s\n", rc, err);
    CHECK(rc == IF_OK);
    CHECK(response.status == 200);
    CHECK(contains(if_buf_cstr(&response.body), "landed"));
    CHECK(contains(response.final_url, "/final"));
    if_http_response_free(&response);
    stop_server(pid);
}

static bool generate_certs(void) {
    char tmpl[] = "/tmp/if_https_test_XXXXXX";
    char *dir = mkdtemp(tmpl);
    if (!dir) return false;
    snprintf(g_dir, sizeof(g_dir), "%s", dir);
    char leaf_ext[512];
    char other_ext[512];
    join_path(leaf_ext, sizeof(leaf_ext), "leaf_ext.cnf");
    join_path(other_ext, sizeof(other_ext), "other_ext.cnf");
    if (!write_text_file(leaf_ext, "subjectAltName=DNS:localhost,IP:127.0.0.1\nbasicConstraints=critical,CA:false\nkeyUsage=critical,digitalSignature\nextendedKeyUsage=serverAuth\n")) return false;
    if (!write_text_file(other_ext, "subjectAltName=DNS:other.example\nbasicConstraints=critical,CA:false\nkeyUsage=critical,digitalSignature\nextendedKeyUsage=serverAuth\n")) return false;
    char cmd[4096];
    const char *ca_ext = "-addext basicConstraints=critical,CA:true -addext keyUsage=critical,keyCertSign,cRLSign";
    snprintf(cmd, sizeof(cmd), "openssl req -x509 -newkey rsa:2048 -keyout %s/ca.key -out %s/ca.pem -days 365 -nodes -subj /CN=IllcaHttpsCA %s >/dev/null 2>&1", g_dir, g_dir, ca_ext);
    if (!run_cmd(cmd)) return false;
    snprintf(cmd, sizeof(cmd), "openssl req -x509 -newkey rsa:2048 -keyout %s/ca2.key -out %s/ca2.pem -days 365 -nodes -subj /CN=IllcaOtherCA %s >/dev/null 2>&1", g_dir, g_dir, ca_ext);
    if (!run_cmd(cmd)) return false;
    snprintf(cmd, sizeof(cmd), "openssl req -newkey rsa:2048 -keyout %s/leaf.key -out %s/leaf.csr -nodes -subj /CN=localhost >/dev/null 2>&1 && openssl x509 -req -in %s/leaf.csr -CA %s/ca.pem -CAkey %s/ca.key -CAcreateserial -out %s/leaf.pem -days 365 -extfile %s >/dev/null 2>&1", g_dir, g_dir, g_dir, g_dir, g_dir, g_dir, leaf_ext);
    if (!run_cmd(cmd)) return false;
    snprintf(cmd, sizeof(cmd), "openssl req -newkey rsa:2048 -keyout %s/other.key -out %s/other.csr -nodes -subj /CN=other.example >/dev/null 2>&1 && openssl x509 -req -in %s/other.csr -CA %s/ca.pem -CAkey %s/ca.key -CAcreateserial -out %s/other.pem -days 365 -extfile %s >/dev/null 2>&1", g_dir, g_dir, g_dir, g_dir, g_dir, g_dir, other_ext);
    if (!run_cmd(cmd)) return false;
    snprintf(cmd, sizeof(cmd), "i=0; while [ $i -lt 40 ]; do cat %s/ca2.pem; i=$((i+1)); done > %s/bundle.pem && cat %s/ca.pem >> %s/bundle.pem", g_dir, g_dir, g_dir, g_dir);
    if (!run_cmd(cmd)) return false;
    return true;
}

static void test_https_with_ca(void) {
    IllcaHttpResponse response;
    char err[512];
    char ca[512];
    char url[256];
    join_path(ca, sizeof(ca), "ca.pem");
    CHECK(if_http_set_ca_file(ca) == IF_OK);
    int port = next_port();
    pid_t pid = start_https_server("leaf.pem", "leaf.key", 4, port, NULL);
    CHECK(pid > 0);
    snprintf(url, sizeof(url), "https://localhost:%d/", port);
    int rc = do_get(url, &response, err, sizeof(err));
    if (rc != IF_OK) printf("https with ca failed rc=%d err=%s\n", rc, err);
    CHECK(rc == IF_OK);
    CHECK(response.status == 200);
    CHECK(response.body.len > 0);
    CHECK(contains(if_buf_cstr(&response.body), "<HTML>"));
    CHECK(contains(response.final_url, "https://localhost"));
    if_http_response_free(&response);
    snprintf(url, sizeof(url), "https://127.0.0.1:%d/", port);
    rc = do_get(url, &response, err, sizeof(err));
    if (rc != IF_OK) printf("https ip san failed rc=%d err=%s\n", rc, err);
    CHECK(rc == IF_OK);
    CHECK(response.status == 200);
    if_http_response_free(&response);
    stop_server(pid);
    CHECK(if_http_set_ca_file(NULL) == IF_OK);
    setenv("IF_CA_FILE", ca, 1);
    port = next_port();
    pid = start_https_server("leaf.pem", "leaf.key", 2, port, NULL);
    CHECK(pid > 0);
    snprintf(url, sizeof(url), "https://localhost:%d/", port);
    rc = do_get(url, &response, err, sizeof(err));
    if (rc != IF_OK) printf("https env ca failed rc=%d err=%s\n", rc, err);
    CHECK(rc == IF_OK);
    CHECK(response.status == 200);
    if_http_response_free(&response);
    stop_server(pid);
    unsetenv("IF_CA_FILE");
}

static void test_https_rejected(void) {
    IllcaHttpResponse response;
    char err[512];
    char ca[512];
    char ca2[512];
    char url[256];
    join_path(ca, sizeof(ca), "ca.pem");
    join_path(ca2, sizeof(ca2), "ca2.pem");
    CHECK(if_http_set_ca_file(ca2) == IF_OK);
    int port = next_port();
    pid_t pid = start_https_server("leaf.pem", "leaf.key", 2, port, NULL);
    CHECK(pid > 0);
    snprintf(url, sizeof(url), "https://localhost:%d/", port);
    int rc = do_get(url, &response, err, sizeof(err));
    printf("wrong ca result rc=%d err=%s\n", rc, err);
    CHECK(rc == IF_ERR_CERT);
    CHECK(contains(err, "certificate"));
    if_http_response_free(&response);
    stop_server(pid);
    CHECK(if_http_set_ca_file(NULL) == IF_OK);
    unsetenv("IF_CA_FILE");
    port = next_port();
    pid = start_https_server("leaf.pem", "leaf.key", 32, port, NULL);
    CHECK(pid > 0);
    snprintf(url, sizeof(url), "https://localhost:%d/", port);
    rc = do_get(url, &response, err, sizeof(err));
    printf("system ca result rc=%d err=%s\n", rc, err);
    CHECK(rc == IF_ERR_CERT);
    CHECK(contains(err, "certificate") || contains(err, "CA"));
    if_http_response_free(&response);
    stop_server(pid);
    CHECK(if_http_set_ca_file(ca) == IF_OK);
    port = next_port();
    pid = start_https_server("other.pem", "other.key", 2, port, NULL);
    CHECK(pid > 0);
    snprintf(url, sizeof(url), "https://localhost:%d/", port);
    rc = do_get(url, &response, err, sizeof(err));
    printf("hostname mismatch result rc=%d err=%s\n", rc, err);
    CHECK(rc == IF_ERR_CERT);
    CHECK(contains(err, "hostname"));
    if_http_response_free(&response);
    stop_server(pid);
    CHECK(if_http_set_ca_file(NULL) == IF_OK);
}

static void test_https_large_bundle(void) {
    IllcaHttpResponse response;
    char err[512];
    char bundle[512];
    char url[256];
    join_path(bundle, sizeof(bundle), "bundle.pem");
    CHECK(if_http_set_ca_file(bundle) == IF_OK);
    int port = next_port();
    pid_t pid = start_https_server("leaf.pem", "leaf.key", 4, port, NULL);
    CHECK(pid > 0);
    snprintf(url, sizeof(url), "https://localhost:%d/", port);
    int rc = do_get(url, &response, err, sizeof(err));
    if (rc != IF_OK) printf("https large bundle failed rc=%d err=%s\n", rc, err);
    CHECK(rc == IF_OK);
    CHECK(response.status == 200);
    if_http_response_free(&response);
    stop_server(pid);
    CHECK(if_http_set_ca_file(NULL) == IF_OK);
}

static void test_cross_scheme_redirects(void) {
    IllcaHttpResponse response;
    char err[512];
    char ca[512];
    char url[256];
    char redirect[512];
    join_path(ca, sizeof(ca), "ca.pem");
    CHECK(if_http_set_ca_file(ca) == IF_OK);
    int https_port = next_port();
    pid_t https_pid = start_https_server("leaf.pem", "leaf.key", 2, https_port, NULL);
    CHECK(https_pid > 0);
    snprintf(redirect, sizeof(redirect), "HTTP/1.1 302 Found\r\nLocation: https://localhost:%d/secure\r\nContent-Length: 0\r\nConnection: close\r\n\r\n", https_port);
    int http_port = next_port();
    pid_t http_pid = start_http_server(http_port, redirect, NULL);
    CHECK(http_pid > 0);
    snprintf(url, sizeof(url), "http://127.0.0.1:%d/start", http_port);
    int rc = do_get(url, &response, err, sizeof(err));
    if (rc != IF_OK) printf("http to https redirect failed rc=%d err=%s\n", rc, err);
    CHECK(rc == IF_OK);
    CHECK(response.status == 200);
    CHECK(contains(response.final_url, "https://localhost"));
    CHECK(contains(response.final_url, "/secure"));
    if_http_response_free(&response);
    stop_server(http_pid);
    stop_server(https_pid);
    http_port = next_port();
    http_pid = start_http_server(http_port, "HTTP/1.1 200 OK\r\nContent-Length: 11\r\nConnection: close\r\n\r\nlanded-http", NULL);
    CHECK(http_pid > 0);
    snprintf(redirect, sizeof(redirect), "HTTP/1.1 302 Found\r\nLocation: http://127.0.0.1:%d/landed\r\nContent-Length: 0\r\nConnection: close\r\n\r\n", http_port);
    https_port = next_port();
    https_pid = start_https_server("leaf.pem", "leaf.key", 1, https_port, redirect);
    CHECK(https_pid > 0);
    snprintf(url, sizeof(url), "https://localhost:%d/start", https_port);
    rc = do_get(url, &response, err, sizeof(err));
    if (rc != IF_OK) printf("https to http redirect failed rc=%d err=%s\n", rc, err);
    CHECK(rc == IF_OK);
    CHECK(response.status == 200);
    CHECK(contains(if_buf_cstr(&response.body), "landed-http"));
    CHECK(contains(response.final_url, "http://127.0.0.1"));
    if_http_response_free(&response);
    stop_server(https_pid);
    stop_server(http_pid);
    CHECK(if_http_set_ca_file(NULL) == IF_OK);
}

int main(void) {
    signal(SIGPIPE, SIG_IGN);
    test_ca_configuration();
    test_plain_http();
    if (system("command -v openssl >/dev/null 2>&1") == 0) {
        CHECK(generate_certs());
        if (g_dir[0] != '\0') {
            test_https_with_ca();
            test_https_rejected();
            test_https_large_bundle();
            test_cross_scheme_redirects();
        }
    } else {
        printf("SKIP openssl not found: https server tests not run\n");
    }
    printf("checks=%d failures=%d\n", checks, failures);
    return failures == 0 ? 0 : 1;
}
