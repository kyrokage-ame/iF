#define _POSIX_C_SOURCE 200809L
#include "illca.h"
#include "if_image.h"
#include <arpa/inet.h>
#include <fcntl.h>
#include <netinet/in.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/select.h>
#include <sys/socket.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

int if_proxy_resolve(const char *url, char *host_out, size_t host_cap, int *port_out, bool *has_auth_out);
bool if_proxy_no_proxy_match(const char *host, int port);
void if_http_clear_cookies(void);
size_t if_http_cookie_count(void);

static int checks = 0;
static int failures = 0;
#define CHECK(cond) do { checks++; if (!(cond)) { failures++; printf("FAIL %s:%d: %s\n", __FILE__, __LINE__, #cond); } } while (0)

static int g_capture_counter = 0;

static bool contains(const char *haystack, const char *needle) {
    return haystack && needle && strstr(haystack, needle) != NULL;
}

static void clear_proxy_env(void) {
    unsetenv("http_proxy");
    unsetenv("HTTP_PROXY");
    unsetenv("https_proxy");
    unsetenv("HTTPS_PROXY");
    unsetenv("no_proxy");
    unsetenv("NO_PROXY");
    unsetenv("all_proxy");
    unsetenv("ALL_PROXY");
}

static void sleep_ms(int ms) {
    struct timespec ts;
    ts.tv_sec = ms / 1000;
    ts.tv_nsec = (long)(ms % 1000) * 1000000L;
    nanosleep(&ts, NULL);
}

static void stop_server(pid_t pid) {
    if (pid <= 0) return;
    for (int i = 0; i < 40; i++) {
        int status = 0;
        if (waitpid(pid, &status, WNOHANG) == pid) return;
        sleep_ms(50);
    }
    kill(pid, SIGKILL);
    int status = 0;
    waitpid(pid, &status, 0);
}

typedef struct {
    const char *data;
    size_t len;
} Response;

static pid_t start_server(const Response *responses, int count, int *port_out, char *capture_path, size_t capture_cap) {
    snprintf(capture_path, capture_cap, "/tmp/if_proxy_test_%d_%d.txt", (int)getpid(), g_capture_counter++);
    unlink(capture_path);
    int listener = socket(AF_INET, SOCK_STREAM, 0);
    if (listener < 0) return -1;
    int reuse = 1;
    setsockopt(listener, SOL_SOCKET, SO_REUSEADDR, &reuse, sizeof(reuse));
    struct sockaddr_in addr;
    memset(&addr, 0, sizeof(addr));
    addr.sin_family = AF_INET;
    addr.sin_addr.s_addr = htonl(0x7f000001);
    addr.sin_port = 0;
    if (bind(listener, (struct sockaddr *)&addr, sizeof(addr)) != 0) { close(listener); return -1; }
    if (listen(listener, 4) != 0) { close(listener); return -1; }
    socklen_t addr_len = sizeof(addr);
    if (getsockname(listener, (struct sockaddr *)&addr, &addr_len) != 0) { close(listener); return -1; }
    *port_out = ntohs(addr.sin_port);
    pid_t pid = fork();
    if (pid == 0) {
        for (int i = 0; i < count; i++) {
            int conn = accept(listener, NULL, NULL);
            if (conn < 0) _exit(1);
            char request[16384];
            size_t used = 0;
            while (used + 1 < sizeof(request)) {
                ssize_t n = recv(conn, request + used, sizeof(request) - used - 1, 0);
                if (n <= 0) break;
                used += (size_t)n;
                request[used] = '\0';
                if (strstr(request, "\r\n\r\n")) break;
            }
            FILE *f = fopen(capture_path, "a");
            if (f) {
                fwrite(request, 1, used, f);
                fputs("\n---REQUEST---\n", f);
                fclose(f);
            }
            size_t sent = 0;
            while (sent < responses[i].len) {
                ssize_t n = send(conn, responses[i].data + sent, responses[i].len - sent, 0);
                if (n <= 0) break;
                sent += (size_t)n;
            }
            close(conn);
        }
        close(listener);
        _exit(0);
    }
    close(listener);
    return pid;
}

static char *read_capture(const char *path) {
    static char buf[65536];
    buf[0] = '\0';
    FILE *f = fopen(path, "r");
    if (!f) return buf;
    size_t n = fread(buf, 1, sizeof(buf) - 1, f);
    buf[n] = '\0';
    fclose(f);
    return buf;
}

static int do_get(const char *url, IllcaHttpResponse *response, char *err, size_t errcap) {
    memset(response, 0, sizeof(*response));
    err[0] = '\0';
    return if_http_get(url, 5, response, err, errcap);
}

static void test_resolve(void) {
    char host[256];
    int port = 0;
    bool has_auth = false;
    clear_proxy_env();
    CHECK(if_proxy_resolve("http://example.com/", host, sizeof(host), &port, &has_auth) == 0);
    CHECK(if_proxy_resolve("https://example.com/", host, sizeof(host), &port, &has_auth) == 0);
    setenv("http_proxy", "http://alice:secret@127.0.0.1:18080", 1);
    CHECK(if_proxy_resolve("http://example.com/", host, sizeof(host), &port, &has_auth) == 1);
    CHECK(strcmp(host, "127.0.0.1") == 0);
    CHECK(port == 18080);
    CHECK(has_auth);
    CHECK(if_proxy_resolve("https://example.com/", host, sizeof(host), &port, &has_auth) == 1);
    CHECK(port == 18080);
    setenv("https_proxy", "http://127.0.0.1:18081", 1);
    CHECK(if_proxy_resolve("https://example.com/", host, sizeof(host), &port, &has_auth) == 1);
    CHECK(port == 18081);
    CHECK(!has_auth);
    CHECK(if_proxy_resolve("http://example.com/", host, sizeof(host), &port, &has_auth) == 1);
    CHECK(port == 18080);
    clear_proxy_env();
    setenv("HTTP_PROXY", "127.0.0.1:3128", 1);
    CHECK(if_proxy_resolve("http://example.com/", host, sizeof(host), &port, &has_auth) == 1);
    CHECK(port == 3128);
    CHECK(!has_auth);
    clear_proxy_env();
    setenv("http_proxy", "http://user%40name:p%3Ass@[::1]:8080", 1);
    CHECK(if_proxy_resolve("http://example.com/", host, sizeof(host), &port, &has_auth) == 1);
    CHECK(strcmp(host, "::1") == 0);
    CHECK(port == 8080);
    CHECK(has_auth);
    clear_proxy_env();
    setenv("http_proxy", "socks5://127.0.0.1:1080", 1);
    CHECK(if_proxy_resolve("http://example.com/", host, sizeof(host), &port, &has_auth) < 0);
    clear_proxy_env();
    setenv("http_proxy", "http://127.0.0.1:18080", 1);
    setenv("no_proxy", "example.com,.internal.test,10.0.0.0/8,host.test:8080", 1);
    CHECK(if_proxy_no_proxy_match("example.com", 80));
    CHECK(if_proxy_no_proxy_match("www.example.com", 443));
    CHECK(if_proxy_no_proxy_match("x.internal.test", 80));
    CHECK(if_proxy_no_proxy_match("10.1.2.3", 80));
    CHECK(!if_proxy_no_proxy_match("11.1.2.3", 80));
    CHECK(if_proxy_no_proxy_match("host.test", 8080));
    CHECK(!if_proxy_no_proxy_match("host.test", 80));
    CHECK(!if_proxy_no_proxy_match("badexample.com", 80));
    CHECK(!if_proxy_no_proxy_match("example.com.evil.test", 80));
    CHECK(if_proxy_resolve("http://www.example.com/", host, sizeof(host), &port, &has_auth) == 0);
    CHECK(if_proxy_resolve("http://other.test/", host, sizeof(host), &port, &has_auth) == 1);
    clear_proxy_env();
    setenv("NO_PROXY", "*", 1);
    CHECK(if_proxy_no_proxy_match("anything.test", 443));
    clear_proxy_env();
}

static void test_http_proxy_absolute_uri(void) {
    clear_proxy_env();
    if_http_clear_cookies();
    const char *body = "via-proxy";
    char response_text[512];
    snprintf(response_text, sizeof(response_text),
             "HTTP/1.1 200 OK\r\nContent-Type: text/plain\r\nContent-Length: %zu\r\nConnection: close\r\n\r\n%s",
             strlen(body), body);
    Response responses[1] = {{response_text, strlen(response_text)}};
    int port = 0;
    char capture[256];
    pid_t pid = start_server(responses, 1, &port, capture, sizeof(capture));
    CHECK(pid > 0);
    char proxy_url[256];
    snprintf(proxy_url, sizeof(proxy_url), "http://alice:secret@127.0.0.1:%d", port);
    setenv("http_proxy", proxy_url, 1);
    IllcaHttpResponse response;
    char err[512];
    int rc = do_get("http://example.test/path?q=1", &response, err, sizeof(err));
    if (rc != 0) printf("http proxy get failed rc=%d err=%s\n", rc, err);
    CHECK(rc == 0);
    CHECK(response.status == 200);
    CHECK(response.body.len == strlen(body));
    CHECK(contains(if_buf_cstr(&response.body), body));
    CHECK(!contains(err, "secret"));
    if_http_response_free(&response);
    stop_server(pid);
    char *request = read_capture(capture);
    CHECK(contains(request, "GET http://example.test/path?q=1 HTTP/1.1"));
    CHECK(contains(request, "Host: example.test"));
    CHECK(contains(request, "Proxy-Authorization: Basic YWxpY2U6c2VjcmV0"));
    CHECK(contains(request, "Chrome/"));
    CHECK(contains(request, "Illca/"));
    CHECK(contains(request, "Accept-Encoding: gzip"));
    clear_proxy_env();
}

static void test_connect_rejected(void) {
    clear_proxy_env();
    const char *response_text = "HTTP/1.1 403 Forbidden\r\nContent-Length: 0\r\nConnection: close\r\n\r\n";
    Response responses[1] = {{response_text, strlen(response_text)}};
    int port = 0;
    char capture[256];
    pid_t pid = start_server(responses, 1, &port, capture, sizeof(capture));
    CHECK(pid > 0);
    char proxy_url[256];
    snprintf(proxy_url, sizeof(proxy_url), "http://alice:secret@127.0.0.1:%d", port);
    setenv("https_proxy", proxy_url, 1);
    IllcaHttpResponse response;
    char err[512];
    int rc = do_get("https://example.test/", &response, err, sizeof(err));
    CHECK(rc != 0);
    CHECK(contains(err, "proxy CONNECT failed with status 403"));
    CHECK(!contains(err, "secret"));
    if_http_response_free(&response);
    stop_server(pid);
    char *request = read_capture(capture);
    CHECK(contains(request, "CONNECT example.test:443 HTTP/1.1"));
    CHECK(contains(request, "Proxy-Authorization: Basic YWxpY2U6c2VjcmV0"));
    clear_proxy_env();
}

static bool write_text_file(const char *path, const char *text) {
    FILE *f = fopen(path, "w");
    if (!f) return false;
    fputs(text, f);
    fclose(f);
    return true;
}

static pid_t start_connect_relay(int target_port, int *port_out, char *capture_path, size_t capture_cap) {
    snprintf(capture_path, capture_cap, "/tmp/if_proxy_test_%d_%d.txt", (int)getpid(), g_capture_counter++);
    unlink(capture_path);
    int listener = socket(AF_INET, SOCK_STREAM, 0);
    if (listener < 0) return -1;
    int reuse = 1;
    setsockopt(listener, SOL_SOCKET, SO_REUSEADDR, &reuse, sizeof(reuse));
    struct sockaddr_in addr;
    memset(&addr, 0, sizeof(addr));
    addr.sin_family = AF_INET;
    addr.sin_addr.s_addr = htonl(0x7f000001);
    addr.sin_port = 0;
    if (bind(listener, (struct sockaddr *)&addr, sizeof(addr)) != 0) { close(listener); return -1; }
    if (listen(listener, 4) != 0) { close(listener); return -1; }
    socklen_t addr_len = sizeof(addr);
    if (getsockname(listener, (struct sockaddr *)&addr, &addr_len) != 0) { close(listener); return -1; }
    *port_out = ntohs(addr.sin_port);
    pid_t pid = fork();
    if (pid == 0) {
        int conn = accept(listener, NULL, NULL);
        if (conn < 0) _exit(1);
        char request[16384];
        size_t used = 0;
        while (used + 1 < sizeof(request)) {
            ssize_t n = recv(conn, request + used, sizeof(request) - used - 1, 0);
            if (n <= 0) break;
            used += (size_t)n;
            request[used] = '\0';
            if (strstr(request, "\r\n\r\n")) break;
        }
        FILE *f = fopen(capture_path, "w");
        if (f) { fwrite(request, 1, used, f); fclose(f); }
        int upstream = socket(AF_INET, SOCK_STREAM, 0);
        struct sockaddr_in target;
        memset(&target, 0, sizeof(target));
        target.sin_family = AF_INET;
        target.sin_addr.s_addr = htonl(0x7f000001);
        target.sin_port = htons((unsigned short)target_port);
        if (connect(upstream, (struct sockaddr *)&target, sizeof(target)) != 0) _exit(1);
        const char *ok = "HTTP/1.1 200 Connection Established\r\n\r\n";
        if (send(conn, ok, strlen(ok), 0) <= 0) _exit(1);
        for (;;) {
            fd_set read_set;
            FD_ZERO(&read_set);
            FD_SET(conn, &read_set);
            FD_SET(upstream, &read_set);
            int max_fd = conn > upstream ? conn : upstream;
            struct timeval tv;
            tv.tv_sec = 15;
            tv.tv_usec = 0;
            if (select(max_fd + 1, &read_set, NULL, NULL, &tv) <= 0) break;
            char buf[16384];
            if (FD_ISSET(conn, &read_set)) {
                ssize_t n = recv(conn, buf, sizeof(buf), 0);
                if (n <= 0) break;
                ssize_t sent = 0;
                while (sent < n) {
                    ssize_t m = send(upstream, buf + sent, (size_t)(n - sent), 0);
                    if (m <= 0) _exit(0);
                    sent += m;
                }
            }
            if (FD_ISSET(upstream, &read_set)) {
                ssize_t n = recv(upstream, buf, sizeof(buf), 0);
                if (n <= 0) break;
                ssize_t sent = 0;
                while (sent < n) {
                    ssize_t m = send(conn, buf + sent, (size_t)(n - sent), 0);
                    if (m <= 0) _exit(0);
                    sent += m;
                }
            }
        }
        close(conn);
        close(upstream);
        close(listener);
        _exit(0);
    }
    close(listener);
    return pid;
}

static void test_connect_tls(void) {
    clear_proxy_env();
    char dir_template[] = "/tmp/if_proxy_tls_XXXXXX";
    char *dir = mkdtemp(dir_template);
    CHECK(dir != NULL);
    if (!dir) return;
    char ext_path[512];
    snprintf(ext_path, sizeof(ext_path), "%s/leaf_ext.cnf", dir);
    CHECK(write_text_file(ext_path, "subjectAltName=DNS:localhost,IP:127.0.0.1\nbasicConstraints=critical,CA:false\nkeyUsage=critical,digitalSignature\nextendedKeyUsage=serverAuth\n"));
    char cmd[4096];
    snprintf(cmd, sizeof(cmd),
             "openssl req -x509 -newkey rsa:2048 -keyout %s/ca.key -out %s/ca.pem -days 30 -nodes -subj /CN=IllcaProxyCA "
             "-addext basicConstraints=critical,CA:true -addext keyUsage=critical,keyCertSign,cRLSign >/dev/null 2>&1 && "
             "openssl req -newkey rsa:2048 -keyout %s/leaf.key -out %s/leaf.csr -nodes -subj /CN=localhost >/dev/null 2>&1 && "
             "openssl x509 -req -in %s/leaf.csr -CA %s/ca.pem -CAkey %s/ca.key -CAcreateserial -out %s/leaf.pem -days 30 -extfile %s >/dev/null 2>&1",
             dir, dir, dir, dir, dir, dir, dir, dir, ext_path);
    int setup_rc = system(cmd);
    CHECK(setup_rc == 0);
    if (setup_rc != 0) return;
    int tls_port = 0;
    {
        int probe = socket(AF_INET, SOCK_STREAM, 0);
        struct sockaddr_in addr;
        memset(&addr, 0, sizeof(addr));
        addr.sin_family = AF_INET;
        addr.sin_addr.s_addr = htonl(0x7f000001);
        addr.sin_port = 0;
        bind(probe, (struct sockaddr *)&addr, sizeof(addr));
        socklen_t addr_len = sizeof(addr);
        getsockname(probe, (struct sockaddr *)&addr, &addr_len);
        tls_port = ntohs(addr.sin_port);
        close(probe);
    }
    char cert_path[512];
    char key_path[512];
    char ca_path[512];
    snprintf(cert_path, sizeof(cert_path), "%s/leaf.pem", dir);
    snprintf(key_path, sizeof(key_path), "%s/leaf.key", dir);
    snprintf(ca_path, sizeof(ca_path), "%s/ca.pem", dir);
    pid_t tls_pid = fork();
    if (tls_pid == 0) {
        int devnull = open("/dev/null", O_WRONLY);
        if (devnull >= 0) { dup2(devnull, 1); dup2(devnull, 2); }
        char port_str[16];
        snprintf(port_str, sizeof(port_str), "%d", tls_port);
        execlp("openssl", "openssl", "s_server", "-accept", port_str, "-cert", cert_path, "-key", key_path,
               "-www", "-naccept", "1", "-tls1_3", "-alpn", "http/1.1", (char *)NULL);
        _exit(127);
    }
    sleep_ms(400);
    int proxy_port = 0;
    char capture[256];
    pid_t proxy_pid = start_connect_relay(tls_port, &proxy_port, capture, sizeof(capture));
    CHECK(proxy_pid > 0);
    char proxy_url[256];
    snprintf(proxy_url, sizeof(proxy_url), "http://alice:secret@127.0.0.1:%d", proxy_port);
    setenv("https_proxy", proxy_url, 1);
    CHECK(if_http_set_ca_file(ca_path) == 0);
    char url[256];
    snprintf(url, sizeof(url), "https://localhost:%d/", tls_port);
    IllcaHttpResponse response;
    char err[512];
    int rc = do_get(url, &response, err, sizeof(err));
    if (rc != 0) printf("connect tls get failed rc=%d err=%s\n", rc, err);
    CHECK(rc == 0);
    CHECK(response.status == 200);
    CHECK(response.body.len > 0);
    CHECK(contains(if_buf_cstr(&response.body), "<HTML>"));
    if_http_response_free(&response);
    CHECK(if_http_set_ca_file(NULL) == 0);
    stop_server(proxy_pid);
    stop_server(tls_pid);
    char *request = read_capture(capture);
    char expected_connect[128];
    snprintf(expected_connect, sizeof(expected_connect), "CONNECT localhost:%d HTTP/1.1", tls_port);
    CHECK(contains(request, expected_connect));
    CHECK(contains(request, "Proxy-Authorization: Basic YWxpY2U6c2VjcmV0"));
    clear_proxy_env();
}

static void test_no_proxy_direct(void) {
    clear_proxy_env();
    const char *response_text = "HTTP/1.1 200 OK\r\nContent-Length: 6\r\nConnection: close\r\n\r\ndirect";
    Response responses[1] = {{response_text, strlen(response_text)}};
    int port = 0;
    char capture[256];
    pid_t pid = start_server(responses, 1, &port, capture, sizeof(capture));
    CHECK(pid > 0);
    setenv("http_proxy", "http://127.0.0.1:1", 1);
    setenv("no_proxy", "127.0.0.1", 1);
    char url[256];
    snprintf(url, sizeof(url), "http://127.0.0.1:%d/plain", port);
    IllcaHttpResponse response;
    char err[512];
    int rc = do_get(url, &response, err, sizeof(err));
    if (rc != 0) printf("no_proxy direct failed rc=%d err=%s\n", rc, err);
    CHECK(rc == 0);
    CHECK(response.status == 200);
    CHECK(contains(if_buf_cstr(&response.body), "direct"));
    if_http_response_free(&response);
    stop_server(pid);
    char *request = read_capture(capture);
    CHECK(contains(request, "GET /plain HTTP/1.1"));
    CHECK(!contains(request, "Proxy-Authorization"));
    clear_proxy_env();
}

static void test_gzip_and_cookie(void) {
    clear_proxy_env();
    if_http_clear_cookies();
    CHECK(if_http_cookie_count() == 0);
    const char *plain = "<html><head><title>gz</title></head><body>compressed-body-content</body></html>";
    uint8_t *gz = NULL;
    size_t gz_len = 0;
    CHECK(if_gzip_compress((const uint8_t *)plain, strlen(plain), &gz, &gz_len) == 0);
    CHECK(gz != NULL && gz_len > 0);
    static char response_buf[8192];
    int header_len = snprintf(response_buf, sizeof(response_buf),
                              "HTTP/1.1 200 OK\r\nContent-Type: text/html\r\nContent-Encoding: gzip\r\nContent-Length: %zu\r\nConnection: close\r\n\r\n",
                              gz_len);
    memcpy(response_buf + header_len, gz, gz_len);
    Response gzip_responses[1] = {{response_buf, (size_t)header_len + gz_len}};
    int port = 0;
    char capture[256];
    pid_t pid = start_server(gzip_responses, 1, &port, capture, sizeof(capture));
    CHECK(pid > 0);
    char url[256];
    snprintf(url, sizeof(url), "http://127.0.0.1:%d/gz", port);
    IllcaHttpResponse response;
    char err[512];
    int rc = do_get(url, &response, err, sizeof(err));
    if (rc != 0) printf("gzip get failed rc=%d err=%s\n", rc, err);
    CHECK(rc == 0);
    CHECK(response.status == 200);
    CHECK(response.body.len == strlen(plain));
    CHECK(contains(if_buf_cstr(&response.body), "compressed-body-content"));
    if_http_response_free(&response);
    stop_server(pid);
    free(gz);

    const char *first = "HTTP/1.1 302 Found\r\nLocation: /final\r\nSet-Cookie: session=abc123; Path=/; HttpOnly\r\nContent-Length: 0\r\nConnection: close\r\n\r\n";
    const char *second = "HTTP/1.1 200 OK\r\nContent-Length: 6\r\nConnection: close\r\n\r\nlanded";
    Response cookie_responses[2] = {{first, strlen(first)}, {second, strlen(second)}};
    pid = start_server(cookie_responses, 2, &port, capture, sizeof(capture));
    CHECK(pid > 0);
    snprintf(url, sizeof(url), "http://127.0.0.1:%d/start", port);
    rc = do_get(url, &response, err, sizeof(err));
    if (rc != 0) printf("cookie get failed rc=%d err=%s\n", rc, err);
    CHECK(rc == 0);
    CHECK(response.status == 200);
    CHECK(contains(if_buf_cstr(&response.body), "landed"));
    CHECK(if_http_cookie_count() >= 1);
    if_http_response_free(&response);
    stop_server(pid);
    char *requests = read_capture(capture);
    CHECK(contains(requests, "GET /start HTTP/1.1"));
    CHECK(contains(requests, "GET /final HTTP/1.1"));
    CHECK(contains(requests, "Cookie: session=abc123"));
    if_http_clear_cookies();
    CHECK(if_http_cookie_count() == 0);
    clear_proxy_env();
}

int main(void) {
    clear_proxy_env();
    unsetenv("IF_CA_FILE");
    test_resolve();
    test_http_proxy_absolute_uri();
    test_connect_rejected();
    test_connect_tls();
    test_no_proxy_direct();
    test_gzip_and_cookie();
    clear_proxy_env();
    printf("test_proxy: %d checks, %d failures\n", checks, failures);
    return failures ? 1 : 0;
}
