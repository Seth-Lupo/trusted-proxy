/******************************************************************************
 *                                                                            *
 *                              tls_handler.h                                 *
 *                                                                            *
 *     Authors:      Seth Lupo                                                *
 *     Class:        CS112                                                    *
 *     Assignment:   Final Project                                            *
 *                                                                            *
 *     TLS/SSL operations for HTTPS interception.                             *
 *                                                                            *
 ******************************************************************************/

#ifndef TLS_HANDLER_H
#define TLS_HANDLER_H

#include <openssl/ssl.h>
#include <stddef.h>

SSL *tls_accept_client(int client_fd, const char *hostname);
SSL *tls_connect_server(int server_fd, const char *hostname);
ssize_t tls_read(SSL *ssl, void *buffer, size_t size);
ssize_t tls_write(SSL *ssl, const void *buffer, size_t size);
void tls_shutdown(SSL *ssl);

#endif
