/******************************************************************************
 *                                                                            *
 *                                 server.c                                   *
 *                                                                            *
 *     Authors:      Seth Lupo                                                *
 *     Class:        CS112                                                    *
 *     Assignment:   Final Project                                            *
 *                                                                            *
 *     Implementation of threaded proxy server.                               *
 *                                                                            *
 ******************************************************************************/

#include "server.h"
#include "connection.h"
#include "request_handler.h"
#include "response_processor.h"
#include "http_parser.h"
#include "tls_handler.h"
#include "socket_util.h"
#include "util.h"
#include <pthread.h>
#include <unistd.h>
#include <string.h>
#include <assert.h>
#include <errno.h>
#include <sys/socket.h>
#include <netinet/in.h>
#include <sys/select.h>

static volatile int g_running = 1;

/******************************* handle_https_tunnel **************************
 *
 * Handle HTTPS tunnel after CONNECT
 *
 ***************************************/
static int handle_https_tunnel(struct connection *conn)
{
        assert(conn != NULL);

        conn->client_ssl = tls_accept_client(conn->client_fd,
                                            conn->target_host);
        if (conn->client_ssl == NULL) {
                return -1;
        }

        conn->server_ssl = tls_connect_server(conn->server_fd,
                                              conn->target_host);
        if (conn->server_ssl == NULL) {
                return -1;
        }

        conn->state = CONN_HTTPS_MITM;

        fd_set read_fds;
        int max_fd = (conn->client_fd > conn->server_fd) ?
                     conn->client_fd : conn->server_fd;
        struct timeval timeout;

        while (1) {
                FD_ZERO(&read_fds);
                FD_SET(conn->client_fd, &read_fds);
                FD_SET(conn->server_fd, &read_fds);

                timeout.tv_sec = 30;
                timeout.tv_usec = 0;

                int ready = select(max_fd + 1, &read_fds, NULL, NULL, &timeout);
                if (ready < 0) {
                        break;
                } else if (ready == 0) {
                        continue;
                }

                if (FD_ISSET(conn->client_fd, &read_fds)) {
                        char buf[16384];
                        ssize_t n = tls_read(conn->client_ssl, buf, sizeof(buf));
                        if (n <= 0) {
                                break;
                        }

                        ssize_t written = 0;
                        while (written < n) {
                                ssize_t w = tls_write(conn->server_ssl,
                                                     buf + written,
                                                     n - written);
                                if (w <= 0) {
                                        break;
                                }
                                written += w;
                        }
                }

                if (FD_ISSET(conn->server_fd, &read_fds)) {
                        char buf[16384];
                        ssize_t n = tls_read(conn->server_ssl, buf, sizeof(buf));
                        if (n <= 0) {
                                break;
                        }

                        if (!conn->headers_injected) {
                                buffer_append(conn->server_read_buf, buf, n);

                                struct http_response resp;
                                if (parse_response(conn->server_read_buf, &resp) == 0) {
                                        conn->headers_injected = 1;

                                        set_header(resp.headers, &resp.header_count, "X-Proxy", "CS112");

                                        struct buffer *header_buf = buffer_create(4096);
                                        serialize_response(&resp, header_buf);
                                        tls_write(conn->client_ssl, header_buf->data, header_buf->size);
                                        buffer_destroy(header_buf);
                                        free_response(&resp);

                                        if (conn->server_read_buf->size > 0) {
                                                tls_write(conn->client_ssl, conn->server_read_buf->data, conn->server_read_buf->size);
                                                buffer_clear(conn->server_read_buf);
                                        }
                                }
                        } else {
                                tls_write(conn->client_ssl, buf, n);
                        }
                }
        }

        return 0;
}

/******************************* handle_http_connection ***********************
 *
 * Handle HTTP connection
 *
 ***************************************/
static int handle_http_connection(struct connection *conn)
{
        assert(conn != NULL);

        fd_set read_fds;
        int max_fd = (conn->client_fd > conn->server_fd) ?
                     conn->client_fd : conn->server_fd;
        struct timeval timeout;

        while (1) {
                FD_ZERO(&read_fds);
                FD_SET(conn->client_fd, &read_fds);
                if (conn->server_fd >= 0) {
                        FD_SET(conn->server_fd, &read_fds);
                }

                timeout.tv_sec = 30;
                timeout.tv_usec = 0;

                int ready = select(max_fd + 1, &read_fds, NULL, NULL, &timeout);
                if (ready < 0) {
                        break;
                } else if (ready == 0) {
                        continue;
                }

                if (FD_ISSET(conn->client_fd, &read_fds)) {
                        char buf[8192];
                        ssize_t n = read(conn->client_fd, buf, sizeof(buf));
                        if (n <= 0) {
                                break;
                        }

                        buffer_append(conn->client_read_buf, buf, n);

                        struct http_request req;
                        if (parse_request(conn->client_read_buf, &req) == 0) {
                                handle_http_request(conn, &req);
                                free_request(&req);
                        }
                }

                if (conn->server_fd >= 0 &&
                    FD_ISSET(conn->server_fd, &read_fds)) {
                        char buf[8192];
                        ssize_t n = read(conn->server_fd, buf, sizeof(buf));
                        if (n <= 0) {
                                break;
                        }

                        buffer_append(conn->server_read_buf, buf, n);

                        struct http_response resp;
                        if (parse_response(conn->server_read_buf, &resp) == 0) {
                                struct buffer *body_buf = buffer_create(0);

                                if (resp.content_length > 0) {
                                        while (conn->server_read_buf->size <
                                               resp.content_length) {
                                                char more[4096];
                                                ssize_t m = read(
                                                        conn->server_fd,
                                                        more, sizeof(more));
                                                if (m <= 0) {
                                                        break;
                                                }
                                                buffer_append(
                                                        conn->server_read_buf,
                                                        more, m);
                                        }

                                        if (conn->server_read_buf->size >=
                                            resp.content_length) {
                                                buffer_append(
                                                        body_buf,
                                                        conn->server_read_buf->data,
                                                        resp.content_length);
                                                buffer_consume(
                                                        conn->server_read_buf,
                                                        resp.content_length);
                                        }
                                }

                                process_and_forward_response(&resp, body_buf,
                                                             conn->client_fd,
                                                             conn->client_ssl);

                                buffer_destroy(body_buf);
                                free_response(&resp);
                        }
                }
        }

        return 0;
}

/******************************* client_thread ********************************
 *
 * Thread function for handling client connection
 *
 ***************************************/
static void *client_thread(void *arg)
{
        struct connection *conn = (struct connection *)arg;

        char buf[8192];
        ssize_t n = read(conn->client_fd, buf, sizeof(buf));
        if (n <= 0) {
                connection_destroy(conn);
                return NULL;
        }

        buffer_append(conn->client_read_buf, buf, n);

        struct http_request req;
        if (parse_request(conn->client_read_buf, &req) < 0) {
                connection_destroy(conn);
                return NULL;
        }

        if (strcmp(req.method, "CONNECT") == 0) {
                if (handle_connect_request(conn, &req) == 0) {
                        free_request(&req);
                        handle_https_tunnel(conn);
                }
        } else {
                handle_http_request(conn, &req);
                free_request(&req);
                handle_http_connection(conn);
        }

        connection_destroy(conn);
        return NULL;
}

/******************************* server_init **********************************
 *
 * Initialize server on specified port
 *
 ***************************************/
int server_init(int port)
{
        return create_listening_socket(port);
}

/******************************* server_run ***********************************
 *
 * Run server main loop
 *
 ***************************************/
int server_run(int server_fd)
{
        assert(server_fd >= 0);

        while (g_running) {
                struct sockaddr_in client_addr;
                socklen_t addr_len = sizeof(client_addr);

                int client_fd = accept(server_fd,
                                      (struct sockaddr *)&client_addr,
                                      &addr_len);
                if (client_fd < 0) {
                        if (errno == EINTR) {
                                continue;
                        }
                        continue;
                }

                struct connection *conn = connection_create(client_fd);

                pthread_t thread;
                pthread_attr_t attr;
                pthread_attr_init(&attr);
                pthread_attr_setdetachstate(&attr, PTHREAD_CREATE_DETACHED);

                if (pthread_create(&thread, &attr, client_thread, conn) != 0) {
                        connection_destroy(conn);
                }

                pthread_attr_destroy(&attr);
        }

        return 0;
}

/******************************* server_shutdown ******************************
 *
 * Shutdown server
 *
 ***************************************/
void server_shutdown(void)
{
        g_running = 0;
}
