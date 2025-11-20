/******************************************************************************
 *                                                                            *
 *                              socket_util.c                                 *
 *                                                                            *
 *     Authors:      Seth Lupo                                                *
 *     Class:        CS112                                                    *
 *     Assignment:   Final Project                                            *
 *                                                                            *
 *     Implementation of TCP socket operations.                               *
 *                                                                            *
 ******************************************************************************/

#include "socket_util.h"
#include "util.h"
#include <sys/socket.h>
#include <netinet/in.h>
#include <netinet/tcp.h>
#include <arpa/inet.h>
#include <netdb.h>
#include <fcntl.h>
#include <unistd.h>
#include <string.h>
#include <stdio.h>
#include <assert.h>

/******************************* create_listening_socket *********************
 *
 * Create TCP listening socket bound to port
 *
 ***************************************/
int create_listening_socket(int port)
{
        int server_fd;
        struct sockaddr_in address;
        int opt = 1;

        server_fd = socket(AF_INET, SOCK_STREAM, 0);
        if (server_fd < 0) {
                return -1;
        }

        if (setsockopt(server_fd, SOL_SOCKET, SO_REUSEADDR, &opt,
                       sizeof(opt)) < 0) {
                close(server_fd);
                return -1;
        }

        if (setsockopt(server_fd, IPPROTO_TCP, TCP_NODELAY, &opt,
                       sizeof(opt)) < 0) {
        }

        memset(&address, 0, sizeof(address));
        address.sin_family = AF_INET;
        address.sin_addr.s_addr = INADDR_ANY;
        address.sin_port = htons(port);

        if (bind(server_fd, (struct sockaddr *)&address, sizeof(address)) < 0) {
                close(server_fd);
                return -1;
        }

        if (listen(server_fd, 128) < 0) {
                close(server_fd);
                return -1;
        }

        return server_fd;
}

/******************************* connect_to_server ****************************
 *
 * Connect to remote server
 *
 ***************************************/
int connect_to_server(const char *hostname, int port)
{
        assert(hostname != NULL);
        assert(port > 0 && port <= 65535);

        struct addrinfo hints, *res, *rp;
        int sockfd = -1;
        int opt = 1;
        char port_str[16];

        snprintf(port_str, sizeof(port_str), "%d", port);

        memset(&hints, 0, sizeof(hints));
        hints.ai_family = AF_UNSPEC;
        hints.ai_socktype = SOCK_STREAM;

        if (getaddrinfo(hostname, port_str, &hints, &res) != 0) {
                return -1;
        }

        for (rp = res; rp != NULL; rp = rp->ai_next) {
                sockfd = socket(rp->ai_family, rp->ai_socktype,
                               rp->ai_protocol);
                if (sockfd < 0) {
                        continue;
                }

                setsockopt(sockfd, IPPROTO_TCP, TCP_NODELAY, &opt, sizeof(opt));

                if (connect(sockfd, rp->ai_addr, rp->ai_addrlen) == 0) {
                        break;
                }

                close(sockfd);
                sockfd = -1;
        }

        freeaddrinfo(res);

        return sockfd;
}

/******************************* set_socket_nonblocking ***********************
 *
 * Set socket to non-blocking mode
 *
 ***************************************/
int set_socket_nonblocking(int fd)
{
        int flags = fcntl(fd, F_GETFL, 0);
        if (flags < 0) {
                return -1;
        }
        return fcntl(fd, F_SETFL, flags | O_NONBLOCK);
}

/******************************* set_socket_blocking **************************
 *
 * Set socket to blocking mode
 *
 ***************************************/
int set_socket_blocking(int fd)
{
        int flags = fcntl(fd, F_GETFL, 0);
        if (flags < 0) {
                return -1;
        }
        return fcntl(fd, F_SETFL, flags & ~O_NONBLOCK);
}

/******************************* read_from_socket *****************************
 *
 * Read from socket with error handling
 *
 ***************************************/
ssize_t read_from_socket(int fd, void *buffer, size_t size)
{
        assert(buffer != NULL);
        return read(fd, buffer, size);
}

/******************************* write_to_socket ******************************
 *
 * Write to socket with error handling
 *
 ***************************************/
ssize_t write_to_socket(int fd, const void *buffer, size_t size)
{
        assert(buffer != NULL);
        return write(fd, buffer, size);
}
