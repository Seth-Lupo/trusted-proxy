/******************************************************************************
 *                                                                            *
 *                                 buffer.c                                   *
 *                                                                            *
 *     Authors:      Seth Lupo                                                *
 *     Class:        CS112                                                    *
 *     Assignment:   Final Project                                            *
 *                                                                            *
 *     Implementation of dynamic buffer operations.                           *
 *                                                                            *
 ******************************************************************************/

#include "buffer.h"
#include "util.h"
#include <stdlib.h>
#include <string.h>
#include <assert.h>

/******************************* buffer_create ********************************
 *
 * Create a new buffer with specified initial capacity
 *
 ***************************************/
struct buffer *buffer_create(size_t initial_capacity)
{
        struct buffer *buf = safe_malloc(sizeof(struct buffer));

        buf->capacity = initial_capacity > 0 ? initial_capacity : 4096;
        buf->data = safe_malloc(buf->capacity);
        buf->size = 0;

        return buf;
}

/******************************* buffer_destroy *******************************
 *
 * Free buffer resources
 *
 ***************************************/
void buffer_destroy(struct buffer *buf)
{
        if (buf != NULL) {
                free(buf->data);
                free(buf);
        }
}

/******************************* buffer_ensure_capacity ***********************
 *
 * Ensure buffer has at least required capacity
 *
 ***************************************/
int buffer_ensure_capacity(struct buffer *buf, size_t required)
{
        assert(buf != NULL);

        if (buf->capacity >= required) {
                return 0;
        }

        size_t new_capacity = buf->capacity;
        while (new_capacity < required) {
                new_capacity *= 2;
        }

        char *new_data = realloc(buf->data, new_capacity);
        if (new_data == NULL) {
                return -1;
        }

        buf->data = new_data;
        buf->capacity = new_capacity;
        return 0;
}

/******************************* buffer_append ********************************
 *
 * Append data to buffer
 *
 ***************************************/
int buffer_append(struct buffer *buf, const char *data, size_t length)
{
        assert(buf != NULL);
        assert(data != NULL || length == 0);

        if (length == 0) {
                return 0;
        }

        if (buffer_ensure_capacity(buf, buf->size + length) < 0) {
                return -1;
        }

        memcpy(buf->data + buf->size, data, length);
        buf->size += length;
        return 0;
}

/******************************* buffer_consume *******************************
 *
 * Remove consumed data from beginning of buffer
 *
 ***************************************/
void buffer_consume(struct buffer *buf, size_t length)
{
        assert(buf != NULL);
        assert(length <= buf->size);

        if (length == 0) {
                return;
        }

        if (length >= buf->size) {
                buf->size = 0;
                return;
        }

        memmove(buf->data, buf->data + length, buf->size - length);
        buf->size -= length;
}

/******************************* buffer_clear *********************************
 *
 * Clear all data from buffer
 *
 ***************************************/
void buffer_clear(struct buffer *buf)
{
        assert(buf != NULL);
        buf->size = 0;
}

/******************************* buffer_find **********************************
 *
 * Find pattern in buffer
 *
 ***************************************/
char *buffer_find(struct buffer *buf, const char *pattern)
{
        assert(buf != NULL);
        assert(pattern != NULL);

        if (buf->size == 0) {
                return NULL;
        }

        return memmem(buf->data, buf->size, pattern, strlen(pattern));
}

/******************************* buffer_find_crlf_crlf ************************
 *
 * Find end of HTTP headers (CRLF CRLF)
 *
 ***************************************/
char *buffer_find_crlf_crlf(struct buffer *buf)
{
        return buffer_find(buf, "\r\n\r\n");
}
