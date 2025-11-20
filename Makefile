# Makefile for CS112 Final Project - HTTPS Proxy
# Author: Seth Lupo
# Class: CS112

CC = gcc
CFLAGS = -Wall -Wextra -std=c99 -pedantic -O2 -D_GNU_SOURCE
LDFLAGS = -lssl -lcrypto -lpthread

SOURCES = proxy.c server.c connection.c http_parser.c request_handler.c \
          response_processor.c tls_handler.c cert_util.c socket_util.c \
          buffer.c util.c

OBJECTS = $(SOURCES:.c=.o)
TARGET = proxy

all: $(TARGET)

$(TARGET): $(OBJECTS)
	$(CC) $(OBJECTS) $(LDFLAGS) -o $@

%.o: %.c
	$(CC) $(CFLAGS) -c $< -o $@

clean:
	rm -f $(OBJECTS) $(TARGET)

.PHONY: all clean
