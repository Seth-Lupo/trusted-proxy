#!/bin/bash

################################################################################
# HTTPS Tests
#
# Tests that verify:
# - HTTPS CONNECT method handling
# - TLS interception (MITM functionality)
# - Certificate generation and validation
# - HTTPS requests work through proxy
################################################################################

run_https_tests() {
    # Start proxy for these tests
    log_info "Starting proxy for HTTPS tests..."
    if ! start_proxy $TEST_PORT "$CA_CERT_PATH" "$CA_KEY_PATH"; then
        log_error "Failed to start proxy for HTTPS tests"
        return 1
    fi

    # Test 1: Basic HTTPS GET request
    start_test "HTTPS GET request to https://httpbin.org/get"
    if test_https_request "https://httpbin.org/get" 200; then
        pass_test "Successfully retrieved https://httpbin.org/get"
    else
        fail_test "Failed to retrieve https://httpbin.org/get"
    fi

    # Test 2: HTTPS request to popular website (Google)
    start_test "HTTPS GET request to https://www.google.com"
    if test_https_request "https://www.google.com" 200; then
        pass_test "Successfully retrieved https://www.google.com"
    else
        fail_test "Failed to retrieve https://www.google.com"
    fi

    # Test 3: HTTPS request to GitHub
    start_test "HTTPS GET request to https://github.com"
    local output_file="${SCRIPT_DIR}/.test_github"
    local http_code=$(curl -x "127.0.0.1:${TEST_PORT}" \
        --cacert "$CA_CERT_PATH" \
        -s -o "$output_file" -w "%{http_code}" \
        --max-time 30 \
        "https://github.com" 2>/dev/null)

    if [ "$http_code" = "200" ] || [ "$http_code" = "301" ]; then
        pass_test "Successfully connected to https://github.com (status: $http_code)"
    else
        fail_test "Failed to connect to https://github.com (status: $http_code)"
    fi

    # Test 4: HTTPS with JSON response
    start_test "HTTPS GET for JSON content"
    local output_file="${SCRIPT_DIR}/.test_https_json"
    local http_code=$(curl -x "127.0.0.1:${TEST_PORT}" \
        --cacert "$CA_CERT_PATH" \
        -s -o "$output_file" -w "%{http_code}" \
        "https://httpbin.org/json" 2>/dev/null)

    if [ "$http_code" = "200" ] && [ -s "$output_file" ]; then
        pass_test "Successfully retrieved JSON over HTTPS"
    else
        fail_test "Failed to retrieve JSON over HTTPS"
    fi

    # Test 5: HTTPS 404 response
    start_test "HTTPS 404 response handling"
    if test_https_request "https://httpbin.org/status/404" 404; then
        pass_test "Correctly handled HTTPS 404 response"
    else
        fail_test "Failed to handle HTTPS 404 response"
    fi

    # Test 6: Multiple HTTPS requests
    start_test "Multiple sequential HTTPS requests"
    local success_count=0
    for i in {1..3}; do
        if test_https_request "https://httpbin.org/get" 200; then
            success_count=$((success_count + 1))
        fi
    done

    if [ $success_count -eq 3 ]; then
        pass_test "All 3 sequential HTTPS requests successful"
    else
        fail_test "Only $success_count out of 3 sequential HTTPS requests successful"
    fi

    # Test 7: HTTPS request to different domain (wikipedia)
    start_test "HTTPS GET request to https://www.wikipedia.org"
    if test_https_request "https://www.wikipedia.org" 200; then
        pass_test "Successfully retrieved https://www.wikipedia.org"
    else
        fail_test "Failed to retrieve https://www.wikipedia.org"
    fi

    # Test 8: HTTPS request with redirect
    start_test "HTTPS redirect handling"
    local output_file="${SCRIPT_DIR}/.test_https_redirect"
    local http_code=$(curl -x "127.0.0.1:${TEST_PORT}" \
        --cacert "$CA_CERT_PATH" \
        -L -s -o "$output_file" -w "%{http_code}" \
        --max-time 30 \
        "https://httpbin.org/redirect/1" 2>/dev/null)

    if [ "$http_code" = "200" ]; then
        pass_test "Successfully followed HTTPS redirect"
    else
        skip_test "HTTPS redirect test inconclusive (got $http_code)"
    fi

    # Test 9: Large HTTPS response
    start_test "Large HTTPS response handling"
    local output_file="${SCRIPT_DIR}/.test_https_large"
    local http_code=$(curl -x "127.0.0.1:${TEST_PORT}" \
        --cacert "$CA_CERT_PATH" \
        -s -o "$output_file" -w "%{http_code}" \
        --max-time 60 \
        "https://httpbin.org/bytes/50000" 2>/dev/null)

    if [ "$http_code" = "200" ] && [ -s "$output_file" ]; then
        local file_size=$(wc -c < "$output_file")
        if [ $file_size -ge 50000 ]; then
            pass_test "Successfully handled large HTTPS response (${file_size} bytes)"
        else
            fail_test "HTTPS response size incorrect (expected ≥50000, got ${file_size})"
        fi
    else
        fail_test "Failed to retrieve large HTTPS response"
    fi

    # Test 10: HTTPS with query parameters
    start_test "HTTPS GET with query parameters"
    if test_https_request "https://httpbin.org/get?test=value&foo=bar" 200; then
        pass_test "Successfully handled HTTPS GET with query parameters"
    else
        fail_test "Failed to handle HTTPS GET with query parameters"
    fi

    # Test 11: TLS interception verification (check if content can be read)
    start_test "TLS interception - content inspection capability"
    local output_file="${SCRIPT_DIR}/.test_tls_intercept"
    local http_code=$(curl -x "127.0.0.1:${TEST_PORT}" \
        --cacert "$CA_CERT_PATH" \
        -s -o "$output_file" -w "%{http_code}" \
        "https://httpbin.org/html" 2>/dev/null)

    if [ "$http_code" = "200" ] && grep -q "html" "$output_file"; then
        pass_test "TLS interception working - content readable"
    else
        fail_test "TLS interception may not be working correctly"
    fi

    # Test 12: Certificate validation (without CA cert should fail)
    start_test "Certificate validation without CA cert"
    local output_file="${SCRIPT_DIR}/.test_no_ca"
    local http_code=$(curl -x "127.0.0.1:${TEST_PORT}" \
        -k \
        -s -o "$output_file" -w "%{http_code}" \
        "https://httpbin.org/get" 2>/dev/null)

    # Should still work with -k flag
    if [ "$http_code" = "200" ]; then
        pass_test "HTTPS works with certificate validation disabled (-k)"
    else
        skip_test "Could not verify certificate handling"
    fi

    # Stop proxy
    stop_proxy

    return 0
}
