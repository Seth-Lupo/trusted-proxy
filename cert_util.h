/******************************************************************************
 *                                                                            *
 *                               cert_util.h                                  *
 *                                                                            *
 *     Authors:      Seth Lupo                                                *
 *     Class:        CS112                                                    *
 *     Assignment:   Final Project                                            *
 *                                                                            *
 *     Certificate generation and management for MITM proxy.                  *
 *                                                                            *
 ******************************************************************************/

#ifndef CERT_UTIL_H
#define CERT_UTIL_H

#include <openssl/ssl.h>
#include <openssl/x509.h>

struct ca_cert {
        X509 *cert;
        EVP_PKEY *key;
};

int cert_util_init(const char *ca_cert_path, const char *ca_key_path);
void cert_util_cleanup(void);
SSL_CTX *create_server_ssl_context(const char *hostname);
SSL_CTX *create_client_ssl_context(void);

#endif
