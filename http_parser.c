/******************************************************************************
 *                                                                            *
 *                              http_parser.c                                 *
 *                                                                            *
 *     Authors:      Seth Lupo                                                *
 *     Class:        CS112                                                    *
 *     Assignment:   Final Project                                            *
 *                                                                            *
 *     Implementation of HTTP parsing and construction.                       *
 *                                                                            *
 ******************************************************************************/

#include "http_parser.h"
#include "util.h"
#include <string.h>
#include <stdlib.h>
#include <stdio.h>
#include <assert.h>
#include <ctype.h>
#include <strings.h>

/******************************* parse_request_line ***************************/
static int parse_request_line(char *line, struct http_request *req)
{
        char *method, *uri, *version;

        method = strtok(line, " ");
        if (method == NULL) {
                return -1;
        }

        uri = strtok(NULL, " ");
        if (uri == NULL) {
                return -1;
        }

        version = strtok(NULL, "\r\n");
        if (version == NULL) {
                return -1;
        }

        strncpy(req->method, method, sizeof(req->method) - 1);
        req->method[sizeof(req->method) - 1] = '\0';
        strncpy(req->uri, uri, sizeof(req->uri) - 1);
        req->uri[sizeof(req->uri) - 1] = '\0';
        strncpy(req->version, version, sizeof(req->version) - 1);
        req->version[sizeof(req->version) - 1] = '\0';

        return 0;
}

/******************************* parse_status_line ****************************/
static int parse_status_line(char *line, struct http_response *resp)
{
        char *version, *status, *reason;

        version = strtok(line, " ");
        if (version == NULL) {
                return -1;
        }

        status = strtok(NULL, " ");
        if (status == NULL) {
                return -1;
        }

        reason = strtok(NULL, "\r\n");
        if (reason == NULL) {
                reason = "";
        }

        strncpy(resp->version, version, sizeof(resp->version) - 1);
        resp->version[sizeof(resp->version) - 1] = '\0';
        resp->status_code = atoi(status);
        strncpy(resp->reason, reason, sizeof(resp->reason) - 1);
        resp->reason[sizeof(resp->reason) - 1] = '\0';

        return 0;
}

/******************************* parse_header_line ****************************/
static int parse_header_line(char *line, struct http_header *header)
{
        char *colon = strchr(line, ':');
        if (colon == NULL) {
                return -1;
        }

        *colon = '\0';
        char *name = trim_whitespace(line);
        char *value = trim_whitespace(colon + 1);

        strncpy(header->name, name, sizeof(header->name) - 1);
        header->name[sizeof(header->name) - 1] = '\0';
        strncpy(header->value, value, sizeof(header->value) - 1);
        header->value[sizeof(header->value) - 1] = '\0';

        return 0;
}

/******************************* parse_headers ********************************/
static int parse_headers(char *header_section, struct http_header *headers,
                        int *count)
{
        char *line = strtok(header_section, "\r\n");

        *count = 0;
        while (line != NULL && *count < MAX_HEADER_COUNT) {
                if (strlen(line) == 0) {
                        break;
                }

                if (parse_header_line(line, &headers[*count]) == 0) {
                        (*count)++;
                }

                line = strtok(NULL, "\r\n");
        }

        return 0;
}

/******************************* parse_request ********************************
 *
 * Parse HTTP request from buffer
 *
 ***************************************/
int parse_request(struct buffer *buf, struct http_request *req)
{
        assert(buf != NULL);
        assert(req != NULL);

        char *end_of_headers = buffer_find_crlf_crlf(buf);
        if (end_of_headers == NULL) {
                return -1;
        }

        size_t header_len = end_of_headers - buf->data + 4;
        char *header_copy = safe_malloc(header_len + 1);
        memcpy(header_copy, buf->data, header_len);
        header_copy[header_len] = '\0';

        memset(req, 0, sizeof(*req));

        char *line_start = header_copy;
        char *line_end = strstr(line_start, "\r\n");
        if (line_end == NULL) {
                free(header_copy);
                return -1;
        }

        *line_end = '\0';
        if (parse_request_line(line_start, req) < 0) {
                free(header_copy);
                return -1;
        }

        char *header_section = line_end + 2;
        parse_headers(header_section, req->headers, &req->header_count);

        const char *content_len_str = get_header(req->headers,
                                                 req->header_count,
                                                 "Content-Length");
        if (content_len_str != NULL) {
                req->content_length = atoi(content_len_str);
        }

        free(header_copy);

        size_t total_len = header_len + req->content_length;
        if (buf->size < total_len) {
                return -1;
        }

        if (req->content_length > 0) {
                req->body = safe_malloc(req->content_length);
                memcpy(req->body, buf->data + header_len, req->content_length);
                req->body_length = req->content_length;
        }

        buffer_consume(buf, total_len);
        return 0;
}

/******************************* parse_response *******************************
 *
 * Parse HTTP response from buffer
 *
 ***************************************/
int parse_response(struct buffer *buf, struct http_response *resp)
{
        assert(buf != NULL);
        assert(resp != NULL);

        char *end_of_headers = buffer_find_crlf_crlf(buf);
        if (end_of_headers == NULL) {
                return -1;
        }

        size_t header_len = end_of_headers - buf->data + 4;
        char *header_copy = safe_malloc(header_len + 1);
        memcpy(header_copy, buf->data, header_len);
        header_copy[header_len] = '\0';

        memset(resp, 0, sizeof(*resp));

        char *line_start = header_copy;
        char *line_end = strstr(line_start, "\r\n");
        if (line_end == NULL) {
                free(header_copy);
                return -1;
        }

        *line_end = '\0';
        if (parse_status_line(line_start, resp) < 0) {
                free(header_copy);
                return -1;
        }

        char *header_section = line_end + 2;
        parse_headers(header_section, resp->headers, &resp->header_count);

        const char *content_len_str = get_header(resp->headers,
                                                 resp->header_count,
                                                 "Content-Length");
        if (content_len_str != NULL) {
                resp->content_length = atoi(content_len_str);
        }

        const char *transfer_encoding = get_header(resp->headers,
                                                   resp->header_count,
                                                   "Transfer-Encoding");
        if (transfer_encoding != NULL &&
            strcasecmp(transfer_encoding, "chunked") == 0) {
                resp->is_chunked = 1;
        }

        free(header_copy);

        buffer_consume(buf, header_len);
        return 0;
}

/******************************* free_request *********************************
 *
 * Free request resources
 *
 ***************************************/
void free_request(struct http_request *req)
{
        if (req != NULL && req->body != NULL) {
                free(req->body);
                req->body = NULL;
        }
}

/******************************* free_response ********************************
 *
 * Free response resources
 *
 ***************************************/
void free_response(struct http_response *resp)
{
        if (resp != NULL && resp->body != NULL) {
                free(resp->body);
                resp->body = NULL;
        }
}

/******************************* get_header ***********************************
 *
 * Get header value by name (case-insensitive)
 *
 ***************************************/
const char *get_header(struct http_header *headers, int count,
                       const char *name)
{
        assert(headers != NULL || count == 0);
        assert(name != NULL);

        for (int i = 0; i < count; i++) {
                if (strcasecmp(headers[i].name, name) == 0) {
                        return headers[i].value;
                }
        }
        return NULL;
}

/******************************* set_header ***********************************
 *
 * Set header value (replace if exists, add if not)
 *
 ***************************************/
void set_header(struct http_header *headers, int *count,
                const char *name, const char *value)
{
        assert(headers != NULL);
        assert(count != NULL);
        assert(name != NULL);
        assert(value != NULL);

        for (int i = 0; i < *count; i++) {
                if (strcasecmp(headers[i].name, name) == 0) {
                        strncpy(headers[i].value, value,
                               sizeof(headers[i].value) - 1);
                        headers[i].value[sizeof(headers[i].value) - 1] = '\0';
                        return;
                }
        }

        if (*count < MAX_HEADER_COUNT) {
                strncpy(headers[*count].name, name,
                       sizeof(headers[*count].name) - 1);
                headers[*count].name[sizeof(headers[*count].name) - 1] = '\0';
                strncpy(headers[*count].value, value,
                       sizeof(headers[*count].value) - 1);
                headers[*count].value[sizeof(headers[*count].value) - 1] = '\0';
                (*count)++;
        }
}

/******************************* remove_header ********************************
 *
 * Remove header by name
 *
 ***************************************/
void remove_header(struct http_header *headers, int *count, const char *name)
{
        assert(headers != NULL);
        assert(count != NULL);
        assert(name != NULL);

        for (int i = 0; i < *count; i++) {
                if (strcasecmp(headers[i].name, name) == 0) {
                        for (int j = i; j < *count - 1; j++) {
                                headers[j] = headers[j + 1];
                        }
                        (*count)--;
                        return;
                }
        }
}

/******************************* serialize_request ****************************
 *
 * Serialize HTTP request to buffer
 *
 ***************************************/
int serialize_request(struct http_request *req, struct buffer *out)
{
        assert(req != NULL);
        assert(out != NULL);

        char line[8192];
        int len;

        len = snprintf(line, sizeof(line), "%s %s %s\r\n",
                      req->method, req->uri, req->version);
        buffer_append(out, line, len);

        for (int i = 0; i < req->header_count; i++) {
                len = snprintf(line, sizeof(line), "%s: %s\r\n",
                              req->headers[i].name, req->headers[i].value);
                buffer_append(out, line, len);
        }

        buffer_append(out, "\r\n", 2);

        if (req->body != NULL && req->body_length > 0) {
                buffer_append(out, req->body, req->body_length);
        }

        return 0;
}

/******************************* serialize_response ***************************
 *
 * Serialize HTTP response to buffer
 *
 ***************************************/
int serialize_response(struct http_response *resp, struct buffer *out)
{
        assert(resp != NULL);
        assert(out != NULL);

        char line[8192];
        int len;

        len = snprintf(line, sizeof(line), "%s %d %s\r\n",
                      resp->version, resp->status_code, resp->reason);
        buffer_append(out, line, len);

        for (int i = 0; i < resp->header_count; i++) {
                len = snprintf(line, sizeof(line), "%s: %s\r\n",
                              resp->headers[i].name, resp->headers[i].value);
                buffer_append(out, line, len);
        }

        buffer_append(out, "\r\n", 2);

        if (resp->body != NULL && resp->body_length > 0) {
                buffer_append(out, resp->body, resp->body_length);
        }

        return 0;
}
