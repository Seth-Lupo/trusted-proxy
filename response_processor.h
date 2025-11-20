/******************************************************************************
 *                                                                            *
 *                          response_processor.h                              *
 *                                                                            *
 *     Authors:      Seth Lupo                                                *
 *     Class:        CS112                                                    *
 *     Assignment:   Final Project                                            *
 *                                                                            *
 *     HTTP response processing and modification.                             *
 *                                                                            *
 ******************************************************************************/

#ifndef RESPONSE_PROCESSOR_H
#define RESPONSE_PROCESSOR_H

#include "http_parser.h"
#include "buffer.h"
#include <openssl/ssl.h>

int inject_proxy_header(struct http_response *resp);
int process_and_forward_response(struct http_response *resp,
                                  struct buffer *body_data,
                                  int client_fd, SSL *client_ssl);

#endif
