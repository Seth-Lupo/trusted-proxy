#!/bin/bash

################################################################################
# Error Handling Tests
#
# Tests that verify:
# - Proxy handles malformed requests gracefully
# - Network errors are handled properly
# - Timeout scenarios work correctly
# - Invalid URLs are rejected appropriately
# - Connection failures don't crash the proxy
################################################################################

run_error_tests() {
    # Start proxy for these tests
    log_info "Starting proxy for error handling tests..."
    if ! start_proxy $TEST_PORT "$CA_CERT_PATH" "$CA_KEY_PATH"; then
        log_error "Failed to start proxy for error handling tests"
        return 1
    fi

    # Test 1: Non-existent domain (DNS failure)
    start_test "Non-existent domain handling"
    local http_code=$(curl -x "127.0.0.1:${TEST_PORT}" \
        -s -o /dev/null -w "%{http_code}" \
        --connect-timeout 10 \
        --max-time 20 \
        "http://this-domain-definitely-does-not-exist-12345.com" 2>/dev/null)

    # Proxy should handle this gracefully (not crash)
    # Check if proxy is still running
    if wait_for_proxy $TEST_PORT 1; then
        pass_test "Proxy handled non-existent domain gracefully (still running)"
    else
        fail_test "Proxy crashed or stopped responding after DNS failure"
    fi

    # Test 2: Connection timeout
    start_test "Connection timeout handling"
    # Use a non-routable IP address that will timeout
    local http_code=$(timeout 15 curl -x "127.0.0.1:${TEST_PORT}" \
        -s -o /dev/null -w "%{http_code}" \
        --connect-timeout 5 \
        --max-time 10 \
        "http://10.255.255.1" 2>/dev/null)

    # Check if proxy is still running
    if wait_for_proxy $TEST_PORT 1; then
        pass_test "Proxy handled connection timeout gracefully"
    else
        fail_test "Proxy crashed or stopped responding after connection timeout"
    fi

    # Test 3: Invalid HTTP request (malformed URL)
    start_test "Malformed URL handling"
    # Try to send invalid request
    (echo -e "GET not-a-valid-url HTTP/1.1\r\n\r\n" | nc -w 5 127.0.0.1 $TEST_PORT) > /dev/null 2>&1

    sleep 1

    # Check if proxy is still running
    if wait_for_proxy $TEST_PORT 1; then
        pass_test "Proxy handled malformed URL gracefully"
    else
        fail_test "Proxy crashed after receiving malformed URL"
    fi

    # Test 4: Empty request
    start_test "Empty request handling"
    (echo -e "\r\n" | nc -w 5 127.0.0.1 $TEST_PORT) > /dev/null 2>&1

    sleep 1

    # Check if proxy is still running
    if wait_for_proxy $TEST_PORT 1; then
        pass_test "Proxy handled empty request gracefully"
    else
        fail_test "Proxy crashed after receiving empty request"
    fi

    # Test 5: Very long URL
    start_test "Very long URL handling"
    local long_path=$(printf 'a%.0s' {1..5000})
    local http_code=$(timeout 10 curl -x "127.0.0.1:${TEST_PORT}" \
        -s -o /dev/null -w "%{http_code}" \
        --connect-timeout 5 \
        --max-time 10 \
        "http://httpbin.org/${long_path}" 2>/dev/null)

    # Check if proxy is still running (it should handle or reject long URLs gracefully)
    if wait_for_proxy $TEST_PORT 1; then
        pass_test "Proxy handled very long URL gracefully"
    else
        fail_test "Proxy crashed after receiving very long URL"
    fi

    # Test 6: Rapid connection/disconnection
    start_test "Rapid connect/disconnect handling"
    for i in {1..10}; do
        (echo -e "GET http://httpbin.org/get HTTP/1.1\r\n\r\n" | nc -w 0 127.0.0.1 $TEST_PORT) > /dev/null 2>&1 &
    done

    sleep 2

    # Check if proxy is still running
    if wait_for_proxy $TEST_PORT 1; then
        pass_test "Proxy handled rapid connect/disconnect gracefully"
    else
        fail_test "Proxy crashed after rapid connect/disconnect"
    fi

    # Test 7: HTTP version handling (HTTP/1.0)
    start_test "HTTP/1.0 request handling"
    local response=$(echo -e "GET http://httpbin.org/get HTTP/1.0\r\nHost: httpbin.org\r\n\r\n" | nc -w 10 127.0.0.1 $TEST_PORT 2>/dev/null)

    if [ -n "$response" ]; then
        pass_test "Proxy handled HTTP/1.0 request"
    else
        skip_test "Could not verify HTTP/1.0 handling"
    fi

    # Check if proxy is still running
    if ! wait_for_proxy $TEST_PORT 1; then
        fail_test "Proxy stopped responding after HTTP/1.0 request"
    fi

    # Test 8: Missing Host header
    start_test "Missing Host header handling"
    local response=$(echo -e "GET /get HTTP/1.1\r\n\r\n" | nc -w 5 127.0.0.1 $TEST_PORT 2>/dev/null)

    # Proxy should handle this gracefully (might reject, but shouldn't crash)
    sleep 1

    if wait_for_proxy $TEST_PORT 1; then
        pass_test "Proxy handled missing Host header gracefully"
    else
        fail_test "Proxy crashed after request with missing Host header"
    fi

    # Test 9: Partial/incomplete request
    start_test "Incomplete request handling"
    (echo -n "GET http://httpbin.org/get HT" | nc -w 2 127.0.0.1 $TEST_PORT) > /dev/null 2>&1

    sleep 1

    # Check if proxy is still running
    if wait_for_proxy $TEST_PORT 1; then
        pass_test "Proxy handled incomplete request gracefully"
    else
        fail_test "Proxy crashed after receiving incomplete request"
    fi

    # Test 10: Binary data in request
    start_test "Binary data in request handling"
    (dd if=/dev/urandom bs=1024 count=1 2>/dev/null | nc -w 2 127.0.0.1 $TEST_PORT) > /dev/null 2>&1

    sleep 1

    # Check if proxy is still running
    if wait_for_proxy $TEST_PORT 1; then
        pass_test "Proxy handled binary data gracefully"
    else
        fail_test "Proxy crashed after receiving binary data"
    fi

    # Test 11: Request to blocked/restricted port
    start_test "Request to non-standard port"
    local http_code=$(timeout 10 curl -x "127.0.0.1:${TEST_PORT}" \
        -s -o /dev/null -w "%{http_code}" \
        --connect-timeout 5 \
        --max-time 10 \
        "http://httpbin.org:8080" 2>/dev/null)

    # Check if proxy is still running
    if wait_for_proxy $TEST_PORT 1; then
        pass_test "Proxy handled non-standard port gracefully"
    else
        fail_test "Proxy crashed after request to non-standard port"
    fi

    # Test 12: Multiple requests on same connection
    start_test "Multiple requests on same connection"
    local response=$(cat <<EOF | nc -w 10 127.0.0.1 $TEST_PORT 2>/dev/null
GET http://httpbin.org/get HTTP/1.1
Host: httpbin.org
Connection: keep-alive

GET http://httpbin.org/get HTTP/1.1
Host: httpbin.org
Connection: close

EOF
)

    # Proxy should handle this (may or may not support keep-alive)
    if wait_for_proxy $TEST_PORT 1; then
        pass_test "Proxy handled multiple requests on same connection"
    else
        fail_test "Proxy crashed on multiple requests per connection"
    fi

    # Test 13: HTTPS request without proper CONNECT
    start_test "HTTPS without CONNECT method"
    local response=$(echo -e "GET https://httpbin.org/get HTTP/1.1\r\nHost: httpbin.org\r\n\r\n" | nc -w 5 127.0.0.1 $TEST_PORT 2>/dev/null)

    sleep 1

    # Proxy should handle or reject this appropriately
    if wait_for_proxy $TEST_PORT 1; then
        pass_test "Proxy handled HTTPS GET without CONNECT gracefully"
    else
        fail_test "Proxy crashed on HTTPS GET without CONNECT"
    fi

    # Test 14: Recovery after error
    start_test "Recovery after error - normal request still works"
    local http_code=$(curl -x "127.0.0.1:${TEST_PORT}" \
        -s -o /dev/null -w "%{http_code}" \
        --connect-timeout 10 \
        --max-time 20 \
        "http://httpbin.org/get" 2>/dev/null)

    if [ "$http_code" = "200" ]; then
        pass_test "Proxy recovered and processed normal request successfully"
    else
        fail_test "Proxy did not recover properly after errors"
    fi

    # Test 15: Proxy stability check
    start_test "Proxy still responsive after error tests"
    if wait_for_proxy $TEST_PORT 2; then
        pass_test "Proxy is still running and responsive"
    else
        fail_test "Proxy is no longer responsive"
    fi

    # Stop proxy
    stop_proxy

    return 0
}
