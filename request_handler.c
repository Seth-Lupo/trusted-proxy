/******************************************************************************
 *                                                                            *
 *                            request_handler.c                               *
 *                                                                            *
 *     Authors:      Seth Lupo                                                *
 *     Class:        CS112                                                    *
 *     Assignment:   Final Project                                            *
 *                                                                            *
 *     Implementation of HTTP request handling.                               *
 *                                                                            *
 ******************************************************************************/

#include "request_handler.h"
#include "socket_util.h"
#include "util.h"
#include <string.h>
#include <stdio.h>
#include <assert.h>
#include <unistd.h>

/******************************* handle_http_request **************************
 *
 * Handle regular HTTP GET request
 *
 ***************************************/
int handle_http_request(struct connection *conn, struct http_request *req)
{
        assert(conn != NULL);
        assert(req != NULL);

        char host[256] = {0};
        int port = 80;

        const char *host_header = get_header(req->headers, req->header_count,
                                            "Host");
        if (host_header == NULL) {
                return -1;
        }

        parse_host_port(host_header, host, sizeof(host), &port);

        if (conn->server_fd < 0) {
                conn->server_fd = connect_to_server(host, port);
                if (conn->server_fd < 0) {
                        return -1;
                }
        }

        strncpy(conn->target_host, host, sizeof(conn->target_host) - 1);
        conn->target_host[sizeof(conn->target_host) - 1] = '\0';
        conn->target_port = port;
        conn->state = CONN_HTTP;

        struct buffer *out_buf = buffer_create(4096);
        serialize_request(req, out_buf);

        ssize_t sent = write(conn->server_fd, out_buf->data, out_buf->size);
        buffer_destroy(out_buf);

        if (sent < 0) {
                return -1;
        }

        return 0;
}

/******************************* handle_connect_request ***********************
 *
 * Handle HTTP CONNECT request for HTTPS tunneling
 *
 ***************************************/
int handle_connect_request(struct connection *conn, struct http_request *req)
{
        assert(conn != NULL);
        assert(req != NULL);

        char host[256] = {0};
        int port = 443;

        parse_host_port(req->uri, host, sizeof(host), &port);

        conn->server_fd = connect_to_server(host, port);
        if (conn->server_fd < 0) {
                const char *error_response = "HTTP/1.1 502 Bad Gateway\r\n\r\n";
                write(conn->client_fd, error_response, strlen(error_response));
                return -1;
        }

        const char *success_response =
                "HTTP/1.1 200 Connection Established\r\n\r\n";
        ssize_t sent = write(conn->client_fd, success_response,
                            strlen(success_response));
        if (sent < 0) {
                return -1;
        }

        connection_set_https(conn, host, port);

        return 0;
}
