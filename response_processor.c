/******************************************************************************
 *                                                                            *
 *                          response_processor.c                              *
 *                                                                            *
 *     Authors:      Seth Lupo                                                *
 *     Class:        CS112                                                    *
 *     Assignment:   Final Project                                            *
 *                                                                            *
 *     Implementation of response processing.                                 *
 *                                                                            *
 ******************************************************************************/

#include "response_processor.h"
#include "tls_handler.h"
#include "util.h"
#include <unistd.h>
#include <string.h>
#include <assert.h>

/******************************* inject_proxy_header **************************
 *
 * Inject X-Proxy:CS112 header into response
 *
 ***************************************/
int inject_proxy_header(struct http_response *resp)
{
        assert(resp != NULL);

        set_header(resp->headers, &resp->header_count, "X-Proxy", "CS112");
        return 0;
}

/******************************* process_and_forward_response *****************
 *
 * Process response and forward to client
 *
 ***************************************/
int process_and_forward_response(struct http_response *resp,
                                  struct buffer *body_data,
                                  int client_fd, SSL *client_ssl)
{
        assert(resp != NULL);

        inject_proxy_header(resp);

        if (body_data != NULL && body_data->size > 0) {
                char content_len_str[32];
                snprintf(content_len_str, sizeof(content_len_str), "%zu",
                        body_data->size);
                set_header(resp->headers, &resp->header_count,
                          "Content-Length", content_len_str);
                remove_header(resp->headers, &resp->header_count,
                             "Transfer-Encoding");
        }

        struct buffer *out_buf = buffer_create(4096);
        serialize_response(resp, out_buf);

        ssize_t sent;
        if (client_ssl != NULL) {
                sent = tls_write(client_ssl, out_buf->data, out_buf->size);
        } else {
                sent = write(client_fd, out_buf->data, out_buf->size);
        }

        buffer_destroy(out_buf);

        if (sent < 0) {
                return -1;
        }

        if (body_data != NULL && body_data->size > 0) {
                if (client_ssl != NULL) {
                        sent = tls_write(client_ssl, body_data->data,
                                        body_data->size);
                } else {
                        sent = write(client_fd, body_data->data,
                                    body_data->size);
                }

                if (sent < 0) {
                        return -1;
                }
        }

        return 0;
}
