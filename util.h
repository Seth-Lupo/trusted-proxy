/******************************************************************************
 *                                                                            *
 *                                  util.h                                    *
 *                                                                            *
 *     Authors:      Seth Lupo                                                *
 *     Class:        CS112                                                    *
 *     Assignment:   Final Project                                            *
 *                                                                            *
 *     Common utility functions and error handling.                           *
 *                                                                            *
 ******************************************************************************/

#ifndef UTIL_H
#define UTIL_H

#include <stddef.h>

void *safe_malloc(size_t size);
char *safe_strdup(const char *str);
int parse_host_port(const char *uri, char *host, size_t host_len, int *port);
char *trim_whitespace(char *str);

#endif
