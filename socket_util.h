/******************************************************************************
 *                                                                            *
 *                              socket_util.h                                 *
 *                                                                            *
 *     Authors:      Seth Lupo                                                *
 *     Class:        CS112                                                    *
 *     Assignment:   Final Project                                            *
 *                                                                            *
 *     TCP socket operations for proxy.                                       *
 *                                                                            *
 ******************************************************************************/

#ifndef SOCKET_UTIL_H
#define SOCKET_UTIL_H

#include <stddef.h>
#include <sys/types.h>

int create_listening_socket(int port);
int connect_to_server(const char *hostname, int port);
int set_socket_nonblocking(int fd);
int set_socket_blocking(int fd);
ssize_t read_from_socket(int fd, void *buffer, size_t size);
ssize_t write_to_socket(int fd, const void *buffer, size_t size);

#endif
