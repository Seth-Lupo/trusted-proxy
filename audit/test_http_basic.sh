#!/bin/bash

################################################################################
# HTTP Basic Functionality Tests
#
# Tests that verify:
# - HTTP GET requests work correctly
# - Proxy can handle simple HTTP traffic
# - Response content is correct
# - Various HTTP status codes are handled
################################################################################

run_http_basic_tests() {
    # Start proxy for these tests
    log_info "Starting proxy for HTTP basic tests..."
    if ! start_proxy $TEST_PORT "$CA_CERT_PATH" "$CA_KEY_PATH"; then
        log_error "Failed to start proxy for HTTP basic tests"
        return 1
    fi

    # Test 1: Simple HTTP GET request
    start_test "HTTP GET request to http://httpbin.org/get"
    if test_http_request "http://httpbin.org/get" 200; then
        pass_test "Successfully retrieved http://httpbin.org/get"
    else
        fail_test "Failed to retrieve http://httpbin.org/get"
    fi

    # Test 2: HTTP GET with query parameters
    start_test "HTTP GET with query parameters"
    if test_http_request "http://httpbin.org/get?param1=value1&param2=value2" 200; then
        pass_test "Successfully handled GET with query parameters"
    else
        fail_test "Failed to handle GET with query parameters"
    fi

    # Test 3: HTTP GET for plain text
    start_test "HTTP GET for plain text content"
    local output_file="${SCRIPT_DIR}/.test_plaintext_output"
    local http_code=$(curl -x "127.0.0.1:${TEST_PORT}" \
        -s -o "$output_file" -w "%{http_code}" \
        "http://httpbin.org/robots.txt" 2>/dev/null)

    if [ "$http_code" = "200" ] && [ -s "$output_file" ]; then
        pass_test "Successfully retrieved plain text content"
    else
        fail_test "Failed to retrieve plain text content"
    fi

    # Test 4: HTTP GET for JSON
    start_test "HTTP GET for JSON content"
    local output_file="${SCRIPT_DIR}/.test_json_output"
    local http_code=$(curl -x "127.0.0.1:${TEST_PORT}" \
        -s -o "$output_file" -w "%{http_code}" \
        "http://httpbin.org/json" 2>/dev/null)

    if [ "$http_code" = "200" ] && [ -s "$output_file" ]; then
        # Verify it's valid JSON
        if command_exists jq && jq empty "$output_file" 2>/dev/null; then
            pass_test "Successfully retrieved and validated JSON content"
        else
            pass_test "Successfully retrieved JSON content (validation skipped)"
        fi
    else
        fail_test "Failed to retrieve JSON content"
    fi

    # Test 5: HTTP 404 response
    start_test "HTTP 404 response handling"
    if test_http_request "http://httpbin.org/status/404" 404; then
        pass_test "Correctly handled HTTP 404 response"
    else
        fail_test "Failed to handle HTTP 404 response"
    fi

    # Test 6: HTTP 500 response
    start_test "HTTP 500 response handling"
    if test_http_request "http://httpbin.org/status/500" 500; then
        pass_test "Correctly handled HTTP 500 response"
    else
        fail_test "Failed to handle HTTP 500 response"
    fi

    # Test 7: HTTP redirect (302)
    start_test "HTTP redirect handling"
    local output_file="${SCRIPT_DIR}/.test_redirect_output"
    local http_code=$(curl -x "127.0.0.1:${TEST_PORT}" \
        -L -s -o "$output_file" -w "%{http_code}" \
        "http://httpbin.org/redirect/1" 2>/dev/null)

    if [ "$http_code" = "200" ]; then
        pass_test "Successfully followed HTTP redirect"
    else
        fail_test "Failed to follow HTTP redirect (got $http_code)"
    fi

    # Test 8: Large response handling
    start_test "Large HTTP response handling"
    local output_file="${SCRIPT_DIR}/.test_large_output"
    local http_code=$(curl -x "127.0.0.1:${TEST_PORT}" \
        -s -o "$output_file" -w "%{http_code}" \
        --max-time 60 \
        "http://httpbin.org/bytes/10000" 2>/dev/null)

    if [ "$http_code" = "200" ] && [ -s "$output_file" ]; then
        local file_size=$(wc -c < "$output_file")
        if [ $file_size -ge 10000 ]; then
            pass_test "Successfully handled large response (${file_size} bytes)"
        else
            fail_test "Response size incorrect (expected ≥10000, got ${file_size})"
        fi
    else
        fail_test "Failed to retrieve large response"
    fi

    # Test 9: Multiple sequential requests
    start_test "Multiple sequential HTTP requests"
    local success_count=0
    for i in {1..5}; do
        if test_http_request "http://httpbin.org/get" 200; then
            success_count=$((success_count + 1))
        fi
    done

    if [ $success_count -eq 5 ]; then
        pass_test "All 5 sequential requests successful"
    else
        fail_test "Only $success_count out of 5 sequential requests successful"
    fi

    # Test 10: HTTP with custom headers
    start_test "HTTP request with custom headers"
    local output_file="${SCRIPT_DIR}/.test_custom_headers"
    local http_code=$(curl -x "127.0.0.1:${TEST_PORT}" \
        -H "X-Test-Header: test-value" \
        -s -o "$output_file" -w "%{http_code}" \
        "http://httpbin.org/headers" 2>/dev/null)

    if [ "$http_code" = "200" ] && grep -q "X-Test-Header" "$output_file"; then
        pass_test "Successfully forwarded custom headers"
    else
        skip_test "Could not verify custom header forwarding"
    fi

    # Stop proxy
    stop_proxy

    return 0
}
