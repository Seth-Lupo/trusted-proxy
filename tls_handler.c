/******************************************************************************
 *                                                                            *
 *                              tls_handler.c                                 *
 *                                                                            *
 *     Authors:      Seth Lupo                                                *
 *     Class:        CS112                                                    *
 *     Assignment:   Final Project                                            *
 *                                                                            *
 *     Implementation of TLS operations.                                      *
 *                                                                            *
 ******************************************************************************/

#include "tls_handler.h"
#include "cert_util.h"
#include "util.h"
#include <assert.h>
#include <errno.h>

/******************************* tls_accept_client ****************************
 *
 * Perform TLS handshake with client
 *
 ***************************************/
SSL *tls_accept_client(int client_fd, const char *hostname)
{
        assert(client_fd >= 0);
        assert(hostname != NULL);

        SSL_CTX *ctx = create_server_ssl_context(hostname);
        if (ctx == NULL) {
                return NULL;
        }

        SSL *ssl = SSL_new(ctx);
        if (ssl == NULL) {
                SSL_CTX_free(ctx);
                return NULL;
        }

        SSL_set_fd(ssl, client_fd);

        if (SSL_accept(ssl) != 1) {
                SSL_free(ssl);
                SSL_CTX_free(ctx);
                return NULL;
        }

        SSL_CTX_free(ctx);
        return ssl;
}

/******************************* tls_connect_server ***************************
 *
 * Perform TLS handshake with upstream server
 *
 ***************************************/
SSL *tls_connect_server(int server_fd, const char *hostname)
{
        assert(server_fd >= 0);
        assert(hostname != NULL);

        SSL_CTX *ctx = create_client_ssl_context();
        if (ctx == NULL) {
                return NULL;
        }

        SSL *ssl = SSL_new(ctx);
        if (ssl == NULL) {
                SSL_CTX_free(ctx);
                return NULL;
        }

        SSL_set_fd(ssl, server_fd);
        SSL_set_tlsext_host_name(ssl, hostname);

        if (SSL_connect(ssl) != 1) {
                SSL_free(ssl);
                SSL_CTX_free(ctx);
                return NULL;
        }

        SSL_CTX_free(ctx);
        return ssl;
}

/******************************* tls_read *************************************
 *
 * Read from SSL connection
 *
 ***************************************/
ssize_t tls_read(SSL *ssl, void *buffer, size_t size)
{
        assert(ssl != NULL);
        assert(buffer != NULL);

        int n = SSL_read(ssl, buffer, size);
        if (n < 0) {
                int err = SSL_get_error(ssl, n);
                if (err == SSL_ERROR_WANT_READ || err == SSL_ERROR_WANT_WRITE) {
                        errno = EAGAIN;
                }
        }
        return n;
}

/******************************* tls_write ************************************
 *
 * Write to SSL connection
 *
 ***************************************/
ssize_t tls_write(SSL *ssl, const void *buffer, size_t size)
{
        assert(ssl != NULL);
        assert(buffer != NULL);

        int n = SSL_write(ssl, buffer, size);
        if (n < 0) {
                int err = SSL_get_error(ssl, n);
                if (err == SSL_ERROR_WANT_READ || err == SSL_ERROR_WANT_WRITE) {
                        errno = EAGAIN;
                }
        }
        return n;
}

/******************************* tls_shutdown *********************************
 *
 * Shutdown SSL connection
 *
 ***************************************/
void tls_shutdown(SSL *ssl)
{
        if (ssl != NULL) {
                SSL_shutdown(ssl);
                SSL_free(ssl);
        }
}
