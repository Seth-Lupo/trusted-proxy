/******************************************************************************
 *                                                                            *
 *                                 server.h                                   *
 *                                                                            *
 *     Authors:      Seth Lupo                                                *
 *     Class:        CS112                                                    *
 *     Assignment:   Final Project                                            *
 *                                                                            *
 *     Threaded proxy server core.                                            *
 *                                                                            *
 ******************************************************************************/

#ifndef SERVER_H
#define SERVER_H

int server_init(int port);
int server_run(int server_fd);
void server_shutdown(void);

#endif
