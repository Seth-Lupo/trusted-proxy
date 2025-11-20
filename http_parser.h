/******************************************************************************
 *                                                                            *
 *                              http_parser.h                                 *
 *                                                                            *
 *     Authors:      Seth Lupo                                                *
 *     Class:        CS112                                                    *
 *     Assignment:   Final Project                                            *
 *                                                                            *
 *     HTTP protocol parsing and construction.                                *
 *                                                                            *
 ******************************************************************************/

#ifndef HTTP_PARSER_H
#define HTTP_PARSER_H

#include "buffer.h"

#define MAX_HEADER_COUNT 128
#define MAX_HEADER_NAME_LEN 256
#define MAX_HEADER_VALUE_LEN 4096

struct http_header {
        char name[MAX_HEADER_NAME_LEN];
        char value[MAX_HEADER_VALUE_LEN];
};

struct http_request {
        char method[16];
        char uri[2048];
        char version[16];
        struct http_header headers[MAX_HEADER_COUNT];
        int header_count;
        char *body;
        size_t body_length;
        size_t content_length;
};

struct http_response {
        char version[16];
        int status_code;
        char reason[128];
        struct http_header headers[MAX_HEADER_COUNT];
        int header_count;
        char *body;
        size_t body_length;
        size_t content_length;
        int is_chunked;
};

int parse_request(struct buffer *buf, struct http_request *req);
int parse_response(struct buffer *buf, struct http_response *resp);
void free_request(struct http_request *req);
void free_response(struct http_response *resp);
const char *get_header(struct http_header *headers, int count,
                       const char *name);
void set_header(struct http_header *headers, int *count,
                const char *name, const char *value);
void remove_header(struct http_header *headers, int *count, const char *name);
int serialize_request(struct http_request *req, struct buffer *out);
int serialize_response(struct http_response *resp, struct buffer *out);

#endif
