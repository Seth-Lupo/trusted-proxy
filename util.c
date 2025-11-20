/******************************************************************************
 *                                                                            *
 *                                  util.c                                    *
 *                                                                            *
 *     Authors:      Seth Lupo                                                *
 *     Class:        CS112                                                    *
 *     Assignment:   Final Project                                            *
 *                                                                            *
 *     Implementation of common utilities.                                    *
 *                                                                            *
 ******************************************************************************/

#include "util.h"
#include <stdlib.h>
#include <string.h>
#include <assert.h>
#include <ctype.h>

/******************************* safe_malloc **********************************
 *
 * Allocate memory with error checking
 *
 ***************************************/
void *safe_malloc(size_t size)
{
        void *ptr = malloc(size);
        if (ptr == NULL && size > 0) {
                exit(1);
        }
        return ptr;
}

/******************************* safe_strdup **********************************
 *
 * Duplicate string with error checking
 *
 ***************************************/
char *safe_strdup(const char *str)
{
        assert(str != NULL);

        char *dup = strdup(str);
        if (dup == NULL) {
                exit(1);
        }
        return dup;
}

/******************************* parse_host_port ******************************
 *
 * Parse host:port from URI or hostname
 *
 * Parameters:
 *              const char *uri: URI or hostname
 *              char *host: output buffer for hostname
 *              size_t host_len: size of host buffer
 *              int *port: output port number
 *
 * Returns: 0 on success, -1 on error
 *
 ***************************************/
int parse_host_port(const char *uri, char *host, size_t host_len, int *port)
{
        assert(uri != NULL);
        assert(host != NULL);
        assert(port != NULL);

        const char *colon = strchr(uri, ':');
        if (colon != NULL) {
                size_t host_part_len = colon - uri;
                if (host_part_len >= host_len) {
                        return -1;
                }
                memcpy(host, uri, host_part_len);
                host[host_part_len] = '\0';
                *port = atoi(colon + 1);
        } else {
                strncpy(host, uri, host_len - 1);
                host[host_len - 1] = '\0';
                *port = 80;
        }

        return 0;
}

/******************************* trim_whitespace ******************************
 *
 * Trim leading and trailing whitespace from string
 *
 ***************************************/
char *trim_whitespace(char *str)
{
        char *end;

        while (isspace((unsigned char)*str)) {
                str++;
        }

        if (*str == '\0') {
                return str;
        }

        end = str + strlen(str) - 1;
        while (end > str && isspace((unsigned char)*end)) {
                end--;
        }

        end[1] = '\0';
        return str;
}
