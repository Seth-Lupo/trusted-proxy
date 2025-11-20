/******************************************************************************
 *                                                                            *
 *                              connection.h                                  *
 *                                                                            *
 *     Authors:      Seth Lupo                                                *
 *     Class:        CS112                                                    *
 *     Assignment:   Final Project                                            *
 *                                                                            *
 *     Connection state management for proxy.                                 *
 *                                                                            *
 ******************************************************************************/

#ifndef CONNECTION_H
#define CONNECTION_H

#include <openssl/ssl.h>
#include "buffer.h"

enum connection_state {
        CONN_INITIAL,
        CONN_HTTP,
        CONN_HTTPS_CONNECT,
        CONN_HTTPS_MITM,
        CONN_CLOSING
};

struct connection {
        int client_fd;
        int server_fd;
        SSL *client_ssl;
        SSL *server_ssl;
        enum connection_state state;
        struct buffer *client_read_buf;
        struct buffer *server_read_buf;
        char target_host[256];
        int target_port;
        int is_https;
        int headers_injected;
};

struct connection *connection_create(int client_fd);
void connection_destroy(struct connection *conn);
void connection_set_https(struct connection *conn, const char *host, int port);

#endif
