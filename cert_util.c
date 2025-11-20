/******************************************************************************
 *                                                                            *
 *                               cert_util.c                                  *
 *                                                                            *
 *     Authors:      Seth Lupo                                                *
 *     Class:        CS112                                                    *
 *     Assignment:   Final Project                                            *
 *                                                                            *
 *     Implementation of certificate generation for MITM.                     *
 *                                                                            *
 ******************************************************************************/

#include "cert_util.h"
#include "util.h"
#include <openssl/pem.h>
#include <openssl/err.h>
#include <openssl/rsa.h>
#include <openssl/bn.h>
#include <openssl/x509v3.h>
#include <string.h>
#include <assert.h>
#include <pthread.h>

static struct ca_cert g_ca;

/* Certificate cache entry */
struct cert_cache_entry {
        char hostname[256];
        SSL_CTX *ctx;
        struct cert_cache_entry *next;
};

static struct cert_cache_entry *g_cert_cache = NULL;
static pthread_mutex_t g_cache_mutex = PTHREAD_MUTEX_INITIALIZER;

/******************************* cert_util_init *******************************
 *
 * Initialize certificate utilities and load CA cert/key
 *
 ***************************************/
int cert_util_init(const char *ca_cert_path, const char *ca_key_path)
{
        assert(ca_cert_path != NULL);
        assert(ca_key_path != NULL);

        FILE *cert_file = fopen(ca_cert_path, "r");
        if (cert_file == NULL) {
                return -1;
        }

        g_ca.cert = PEM_read_X509(cert_file, NULL, NULL, NULL);
        fclose(cert_file);

        if (g_ca.cert == NULL) {
                return -1;
        }

        FILE *key_file = fopen(ca_key_path, "r");
        if (key_file == NULL) {
                X509_free(g_ca.cert);
                return -1;
        }

        g_ca.key = PEM_read_PrivateKey(key_file, NULL, NULL, NULL);
        fclose(key_file);

        if (g_ca.key == NULL) {
                X509_free(g_ca.cert);
                return -1;
        }

        return 0;
}

/******************************* cert_util_cleanup ****************************
 *
 * Cleanup certificate resources
 *
 ***************************************/
void cert_util_cleanup(void)
{
        pthread_mutex_lock(&g_cache_mutex);
        struct cert_cache_entry *entry = g_cert_cache;
        while (entry != NULL) {
                struct cert_cache_entry *next = entry->next;
                SSL_CTX_free(entry->ctx);
                free(entry);
                entry = next;
        }
        g_cert_cache = NULL;
        pthread_mutex_unlock(&g_cache_mutex);

        if (g_ca.cert != NULL) {
                X509_free(g_ca.cert);
                g_ca.cert = NULL;
        }
        if (g_ca.key != NULL) {
                EVP_PKEY_free(g_ca.key);
                g_ca.key = NULL;
        }
}

/******************************* generate_cert_for_host ***********************
 *
 * Generate certificate for target hostname
 * Returns both certificate and private key
 *
 ***************************************/
static X509 *generate_cert_for_host(const char *hostname, EVP_PKEY **out_pkey)
{
        assert(hostname != NULL);
        assert(out_pkey != NULL);

        X509 *cert = X509_new();
        if (cert == NULL) {
                return NULL;
        }

        X509_set_version(cert, 2);
        ASN1_INTEGER_set(X509_get_serialNumber(cert), 1);
        X509_gmtime_adj(X509_get_notBefore(cert), 0);
        X509_gmtime_adj(X509_get_notAfter(cert), 31536000L);

        EVP_PKEY *pkey = EVP_PKEY_new();
        BIGNUM *bn = BN_new();
        RSA *rsa = RSA_new();

        BN_set_word(bn, RSA_F4);
        RSA_generate_key_ex(rsa, 2048, bn, NULL);
        EVP_PKEY_assign_RSA(pkey, rsa);
        BN_free(bn);

        X509_set_pubkey(cert, pkey);

        X509_NAME *name = X509_get_subject_name(cert);
        X509_NAME_add_entry_by_txt(name, "CN", MBSTRING_ASC,
                                   (unsigned char *)hostname, -1, -1, 0);
        X509_set_issuer_name(cert, X509_get_subject_name(g_ca.cert));

        X509_EXTENSION *ext = NULL;
        char san_string[256];
        snprintf(san_string, sizeof(san_string), "DNS:%s", hostname);

        X509V3_CTX ctx;
        X509V3_set_ctx_nodb(&ctx);
        X509V3_set_ctx(&ctx, g_ca.cert, cert, NULL, NULL, 0);

        ext = X509V3_EXT_conf_nid(NULL, &ctx, NID_subject_alt_name, san_string);
        if (ext != NULL) {
                X509_add_ext(cert, ext, -1);
                X509_EXTENSION_free(ext);
        }

        X509_sign(cert, g_ca.key, EVP_sha256());

        *out_pkey = pkey;
        return cert;
}

/******************************* lookup_cached_cert **************************
 *
 * Look up cached SSL context for hostname
 *
 ***************************************/
static SSL_CTX *lookup_cached_cert(const char *hostname)
{
        pthread_mutex_lock(&g_cache_mutex);
        struct cert_cache_entry *entry = g_cert_cache;
        while (entry != NULL) {
                if (strcmp(entry->hostname, hostname) == 0) {
                        SSL_CTX_up_ref(entry->ctx);
                        pthread_mutex_unlock(&g_cache_mutex);
                        return entry->ctx;
                }
                entry = entry->next;
        }
        pthread_mutex_unlock(&g_cache_mutex);
        return NULL;
}

/******************************* cache_cert ***********************************
 *
 * Add SSL context to cache
 *
 ***************************************/
static void cache_cert(const char *hostname, SSL_CTX *ctx)
{
        struct cert_cache_entry *entry = safe_malloc(sizeof(*entry));
        strncpy(entry->hostname, hostname, sizeof(entry->hostname) - 1);
        entry->hostname[sizeof(entry->hostname) - 1] = '\0';
        SSL_CTX_up_ref(ctx);
        entry->ctx = ctx;

        pthread_mutex_lock(&g_cache_mutex);
        entry->next = g_cert_cache;
        g_cert_cache = entry;
        pthread_mutex_unlock(&g_cache_mutex);
}

/******************************* create_server_ssl_context ********************
 *
 * Create SSL context for client-facing connection
 *
 ***************************************/
SSL_CTX *create_server_ssl_context(const char *hostname)
{
        assert(hostname != NULL);

        SSL_CTX *cached = lookup_cached_cert(hostname);
        if (cached != NULL) {
                return cached;
        }

        SSL_CTX *ctx = SSL_CTX_new(TLS_server_method());
        if (ctx == NULL) {
                return NULL;
        }

        EVP_PKEY *pkey = NULL;
        X509 *cert = generate_cert_for_host(hostname, &pkey);
        if (cert == NULL || pkey == NULL) {
                if (cert != NULL) {
                        X509_free(cert);
                }
                if (pkey != NULL) {
                        EVP_PKEY_free(pkey);
                }
                SSL_CTX_free(ctx);
                return NULL;
        }

        if (SSL_CTX_use_certificate(ctx, cert) != 1) {
                X509_free(cert);
                EVP_PKEY_free(pkey);
                SSL_CTX_free(ctx);
                return NULL;
        }

        if (SSL_CTX_use_PrivateKey(ctx, pkey) != 1) {
                X509_free(cert);
                EVP_PKEY_free(pkey);
                SSL_CTX_free(ctx);
                return NULL;
        }

        X509_free(cert);
        EVP_PKEY_free(pkey);

        cache_cert(hostname, ctx);

        return ctx;
}

/******************************* create_client_ssl_context ********************
 *
 * Create SSL context for upstream server connection
 *
 ***************************************/
SSL_CTX *create_client_ssl_context(void)
{
        SSL_CTX *ctx = SSL_CTX_new(TLS_client_method());
        if (ctx == NULL) {
                return NULL;
        }

        SSL_CTX_set_verify(ctx, SSL_VERIFY_NONE, NULL);
        return ctx;
}
