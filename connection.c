/******************************************************************************
 *                                                                            *
 *                              connection.c                                  *
 *                                                                            *
 *     Authors:      Seth Lupo                                                *
 *     Class:        CS112                                                    *
 *     Assignment:   Final Project                                            *
 *                                                                            *
 *     Implementation of connection management.                               *
 *                                                                            *
 ******************************************************************************/

#include "connection.h"
#include "util.h"
#include "tls_handler.h"
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <assert.h>

/******************************* connection_create ****************************
 *
 * Create new connection object
 *
 ***************************************/
struct connection *connection_create(int client_fd)
{
        assert(client_fd >= 0);

        struct connection *conn = safe_malloc(sizeof(struct connection));
        memset(conn, 0, sizeof(*conn));

        conn->client_fd = client_fd;
        conn->server_fd = -1;
        conn->client_ssl = NULL;
        conn->server_ssl = NULL;
        conn->state = CONN_INITIAL;
        conn->client_read_buf = buffer_create(8192);
        conn->server_read_buf = buffer_create(8192);
        conn->is_https = 0;
        conn->headers_injected = 0;

        return conn;
}

/******************************* connection_destroy ***************************
 *
 * Free connection resources
 *
 ***************************************/
void connection_destroy(struct connection *conn)
{
        if (conn == NULL) {
                return;
        }

        if (conn->client_ssl != NULL) {
                tls_shutdown(conn->client_ssl);
        }

        if (conn->server_ssl != NULL) {
                tls_shutdown(conn->server_ssl);
        }

        if (conn->client_fd >= 0) {
                close(conn->client_fd);
        }

        if (conn->server_fd >= 0) {
                close(conn->server_fd);
        }

        buffer_destroy(conn->client_read_buf);
        buffer_destroy(conn->server_read_buf);
        free(conn);
}

/******************************* connection_set_https *************************
 *
 * Configure connection for HTTPS mode
 *
 ***************************************/
void connection_set_https(struct connection *conn, const char *host, int port)
{
        assert(conn != NULL);
        assert(host != NULL);

        strncpy(conn->target_host, host, sizeof(conn->target_host) - 1);
        conn->target_host[sizeof(conn->target_host) - 1] = '\0';
        conn->target_port = port;
        conn->is_https = 1;
        conn->state = CONN_HTTPS_CONNECT;
}
