/******************************************************************************
 *                                                                            *
 *                            request_handler.h                               *
 *                                                                            *
 *     Authors:      Seth Lupo                                                *
 *     Class:        CS112                                                    *
 *     Assignment:   Final Project                                            *
 *                                                                            *
 *     HTTP request handling and processing.                                  *
 *                                                                            *
 ******************************************************************************/

#ifndef REQUEST_HANDLER_H
#define REQUEST_HANDLER_H

#include "connection.h"
#include "http_parser.h"

int handle_http_request(struct connection *conn, struct http_request *req);
int handle_connect_request(struct connection *conn, struct http_request *req);

#endif
