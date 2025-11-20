/******************************************************************************
 *                                                                            *
 *                                  proxy.c                                   *
 *                                                                            *
 *     Authors:      Seth Lupo                                                *
 *     Class:        CS112                                                    *
 *     Assignment:   Final Project                                            *
 *                                                                            *
 *     Main entry point for HTTPS proxy server.                               *
 *                                                                            *
 ******************************************************************************/

#include "server.h"
#include "cert_util.h"
#include "util.h"
#include <stdio.h>
#include <stdlib.h>
#include <signal.h>
#include <unistd.h>

static int g_server_fd = -1;

/******************************* signal_handler *******************************
 *
 * Handle shutdown signals
 *
 ***************************************/
static void signal_handler(int sig)
{
        (void)sig;
        server_shutdown();
        if (g_server_fd >= 0) {
                close(g_server_fd);
        }
        cert_util_cleanup();
        exit(0);
}

/******************************* print_usage **********************************
 *
 * Print usage information
 *
 ***************************************/
static void print_usage(const char *program_name)
{
        fprintf(stderr, "Usage: %s <port> <ca_cert_path> <ca_key_path>\n",
               program_name);
        fprintf(stderr, "\n");
        fprintf(stderr, "Arguments:\n");
        fprintf(stderr, "  port          - Port number to listen on\n");
        fprintf(stderr, "  ca_cert_path  - Path to CA certificate file\n");
        fprintf(stderr, "  ca_key_path   - Path to CA private key file\n");
}

/******************************* main *****************************************
 *
 * Main entry point
 *
 ***************************************/
int main(int argc, char *argv[])
{
        if (argc != 4) {
                print_usage(argv[0]);
                return 1;
        }

        int port = atoi(argv[1]);
        const char *ca_cert_path = argv[2];
        const char *ca_key_path = argv[3];

        if (port <= 0 || port > 65535) {
                return 1;
        }

        signal(SIGINT, signal_handler);
        signal(SIGTERM, signal_handler);

        if (cert_util_init(ca_cert_path, ca_key_path) < 0) {
                return 1;
        }

        g_server_fd = server_init(port);
        if (g_server_fd < 0) {
                cert_util_cleanup();
                return 1;
        }

        int result = server_run(g_server_fd);

        close(g_server_fd);
        cert_util_cleanup();

        return result;
}
