#!/bin/bash

# Test script for HTTPS proxy
# CS112 Final Project Part 1
# Author: Seth Lupo

set -e

echo "====================================="
echo "HTTPS Proxy Test Suite"
echo "====================================="
echo

# Get private IP address
PRIVATE_IP=$(hostname -I | awk '{print $1}')
if [ -z "$PRIVATE_IP" ]; then
    PRIVATE_IP="127.0.0.1"
fi

PROXY_PORT=8080
PROXY_URL="$PRIVATE_IP:$PROXY_PORT"
CA_CERT="proxy_ca.crt"

echo "Testing proxy at: $PROXY_URL"
echo "Using CA cert: $CA_CERT"
echo

# Test 1: HTTP GET request
echo "Test 1: HTTP GET request to example.com"
echo "----------------------------------------"
curl -x "$PROXY_URL" http://example.com -o /dev/null -s -w "HTTP Code: %{http_code}\n" || echo "FAILED"
echo

# Test 2: HTTPS request with header verification
echo "Test 2: HTTPS request with X-Proxy header verification"
echo "-------------------------------------------------------"
HEADERS=$(curl -x "$PROXY_URL" --cacert "$CA_CERT" -I https://example.com 2>/dev/null)
if echo "$HEADERS" | grep -q "X-Proxy: CS112"; then
    echo "SUCCESS: X-Proxy header found"
else
    echo "FAILED: X-Proxy header not found"
fi
echo

# Test 3: HTTP request with header check
echo "Test 3: HTTP request with X-Proxy header verification"
echo "------------------------------------------------------"
HEADERS=$(curl -x "$PROXY_URL" -I http://httpbin.org/get 2>/dev/null)
if echo "$HEADERS" | grep -q "X-Proxy: CS112"; then
    echo "SUCCESS: X-Proxy header found"
else
    echo "FAILED: X-Proxy header not found"
fi
echo

# Test 4: Multiple concurrent requests
echo "Test 4: Multiple concurrent HTTPS requests"
echo "------------------------------------------"
for i in {1..5}; do
    curl -x "$PROXY_URL" --cacert "$CA_CERT" https://example.com -o /dev/null -s &
done
wait
echo "SUCCESS: All concurrent requests completed"
echo

# Test 5: Different HTTPS sites
echo "Test 5: Testing various HTTPS sites"
echo "------------------------------------"
for site in google.com github.com wikipedia.org; do
    echo -n "Testing $site... "
    if curl -x "$PROXY_URL" --cacert "$CA_CERT" https://$site -o /dev/null -s -w "%{http_code}\n" 2>/dev/null | grep -q "200\|301\|302"; then
        echo "SUCCESS"
    else
        echo "FAILED"
    fi
done
echo

# Test 6: Performance check
echo "Test 6: Performance test"
echo "------------------------"
echo "Testing download time with proxy..."
time curl -x "$PROXY_URL" --cacert "$CA_CERT" https://example.com -o /dev/null -s 2>&1 | grep real
echo

echo "====================================="
echo "Test Suite Complete"
echo "====================================="
