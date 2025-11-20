/******************************************************************************
 *                                                                            *
 *                                 buffer.h                                   *
 *                                                                            *
 *     Authors:      Seth Lupo                                                *
 *     Class:        CS112                                                    *
 *     Assignment:   Final Project                                            *
 *                                                                            *
 *     Dynamic buffer for network I/O operations.                             *
 *                                                                            *
 ******************************************************************************/

#ifndef BUFFER_H
#define BUFFER_H

#include <stddef.h>

struct buffer {
        char *data;
        size_t size;
        size_t capacity;
};

struct buffer *buffer_create(size_t initial_capacity);
void buffer_destroy(struct buffer *buf);
int buffer_append(struct buffer *buf, const char *data, size_t length);
int buffer_ensure_capacity(struct buffer *buf, size_t required);
void buffer_consume(struct buffer *buf, size_t length);
void buffer_clear(struct buffer *buf);
char *buffer_find(struct buffer *buf, const char *pattern);
char *buffer_find_crlf_crlf(struct buffer *buf);

#endif
