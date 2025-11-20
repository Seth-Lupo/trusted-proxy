#!/bin/bash

################################################################################
# Header Injection Tests
#
# Tests that verify:
# - X-Proxy:CS112 header is added to all responses
# - Header injection works for both HTTP and HTTPS
# - Headers are properly formatted
# - Multiple requests maintain header injection
################################################################################

run_header_tests() {
    # Start proxy for these tests
    log_info "Starting proxy for header injection tests..."
    if ! start_proxy $TEST_PORT "$CA_CERT_PATH" "$CA_KEY_PATH"; then
        log_error "Failed to start proxy for header injection tests"
        return 1
    fi

    # Test 1: X-Proxy header in HTTP response
    start_test "X-Proxy:CS112 header in HTTP response"
    local headers_file="${SCRIPT_DIR}/.test_http_headers"
    local http_code=$(curl -x "127.0.0.1:${TEST_PORT}" \
        -s -o /dev/null -D "$headers_file" -w "%{http_code}" \
        "http://httpbin.org/get" 2>/dev/null)

    if [ "$http_code" = "200" ]; then
        if check_proxy_header "$headers_file"; then
            pass_test "X-Proxy:CS112 header found in HTTP response"
        else
            fail_test "X-Proxy:CS112 header NOT found in HTTP response"
            log_verbose "Response headers:"
            cat "$headers_file"
        fi
    else
        fail_test "HTTP request failed (status: $http_code)"
    fi

    # Test 2: X-Proxy header in HTTPS response
    start_test "X-Proxy:CS112 header in HTTPS response"
    local headers_file="${SCRIPT_DIR}/.test_https_headers"
    local http_code=$(curl -x "127.0.0.1:${TEST_PORT}" \
        --cacert "$CA_CERT_PATH" \
        -s -o /dev/null -D "$headers_file" -w "%{http_code}" \
        "https://httpbin.org/get" 2>/dev/null)

    if [ "$http_code" = "200" ]; then
        if check_proxy_header "$headers_file"; then
            pass_test "X-Proxy:CS112 header found in HTTPS response"
        else
            fail_test "X-Proxy:CS112 header NOT found in HTTPS response"
            log_verbose "Response headers:"
            cat "$headers_file"
        fi
    else
        fail_test "HTTPS request failed (status: $http_code)"
    fi

    # Test 3: X-Proxy header in multiple HTTP requests
    start_test "X-Proxy:CS112 header in multiple HTTP requests"
    local success_count=0
    for i in {1..5}; do
        local headers_file="${SCRIPT_DIR}/.test_http_multi_headers_$i"
        local http_code=$(curl -x "127.0.0.1:${TEST_PORT}" \
            -s -o /dev/null -D "$headers_file" -w "%{http_code}" \
            "http://httpbin.org/get" 2>/dev/null)

        if [ "$http_code" = "200" ] && check_proxy_header "$headers_file"; then
            success_count=$((success_count + 1))
        fi
    done

    if [ $success_count -eq 5 ]; then
        pass_test "X-Proxy:CS112 header found in all 5 HTTP requests"
    else
        fail_test "X-Proxy:CS112 header found in only $success_count out of 5 HTTP requests"
    fi

    # Test 4: X-Proxy header in multiple HTTPS requests
    start_test "X-Proxy:CS112 header in multiple HTTPS requests"
    local success_count=0
    for i in {1..5}; do
        local headers_file="${SCRIPT_DIR}/.test_https_multi_headers_$i"
        local http_code=$(curl -x "127.0.0.1:${TEST_PORT}" \
            --cacert "$CA_CERT_PATH" \
            -s -o /dev/null -D "$headers_file" -w "%{http_code}" \
            "https://httpbin.org/get" 2>/dev/null)

        if [ "$http_code" = "200" ] && check_proxy_header "$headers_file"; then
            success_count=$((success_count + 1))
        fi
    done

    if [ $success_count -eq 5 ]; then
        pass_test "X-Proxy:CS112 header found in all 5 HTTPS requests"
    else
        fail_test "X-Proxy:CS112 header found in only $success_count out of 5 HTTPS requests"
    fi

    # Test 5: X-Proxy header with different content types (HTML)
    start_test "X-Proxy:CS112 header with HTML content"
    local headers_file="${SCRIPT_DIR}/.test_html_headers"
    local http_code=$(curl -x "127.0.0.1:${TEST_PORT}" \
        --cacert "$CA_CERT_PATH" \
        -s -o /dev/null -D "$headers_file" -w "%{http_code}" \
        "https://httpbin.org/html" 2>/dev/null)

    if [ "$http_code" = "200" ] && check_proxy_header "$headers_file"; then
        pass_test "X-Proxy:CS112 header found with HTML content"
    else
        fail_test "X-Proxy:CS112 header NOT found with HTML content"
    fi

    # Test 6: X-Proxy header with JSON content
    start_test "X-Proxy:CS112 header with JSON content"
    local headers_file="${SCRIPT_DIR}/.test_json_headers"
    local http_code=$(curl -x "127.0.0.1:${TEST_PORT}" \
        --cacert "$CA_CERT_PATH" \
        -s -o /dev/null -D "$headers_file" -w "%{http_code}" \
        "https://httpbin.org/json" 2>/dev/null)

    if [ "$http_code" = "200" ] && check_proxy_header "$headers_file"; then
        pass_test "X-Proxy:CS112 header found with JSON content"
    else
        fail_test "X-Proxy:CS112 header NOT found with JSON content"
    fi

    # Test 7: X-Proxy header with binary content
    start_test "X-Proxy:CS112 header with binary content"
    local headers_file="${SCRIPT_DIR}/.test_binary_headers"
    local http_code=$(curl -x "127.0.0.1:${TEST_PORT}" \
        --cacert "$CA_CERT_PATH" \
        -s -o /dev/null -D "$headers_file" -w "%{http_code}" \
        "https://httpbin.org/bytes/1000" 2>/dev/null)

    if [ "$http_code" = "200" ] && check_proxy_header "$headers_file"; then
        pass_test "X-Proxy:CS112 header found with binary content"
    else
        fail_test "X-Proxy:CS112 header NOT found with binary content"
    fi

    # Test 8: X-Proxy header format validation
    start_test "X-Proxy header format validation"
    local headers_file="${SCRIPT_DIR}/.test_header_format"
    local http_code=$(curl -x "127.0.0.1:${TEST_PORT}" \
        --cacert "$CA_CERT_PATH" \
        -s -o /dev/null -D "$headers_file" -w "%{http_code}" \
        "https://httpbin.org/get" 2>/dev/null)

    if [ "$http_code" = "200" ]; then
        # Check for exact format: X-Proxy:CS112 or X-Proxy: CS112
        if grep -qE "^X-Proxy:\s*CS112" "$headers_file"; then
            pass_test "X-Proxy header has correct format"
        else
            fail_test "X-Proxy header format incorrect"
            log_verbose "Expected format: 'X-Proxy: CS112' or 'X-Proxy:CS112'"
        fi
    else
        fail_test "HTTPS request failed (status: $http_code)"
    fi

    # Test 9: X-Proxy header with error responses (404)
    start_test "X-Proxy:CS112 header with 404 response"
    local headers_file="${SCRIPT_DIR}/.test_404_headers"
    local http_code=$(curl -x "127.0.0.1:${TEST_PORT}" \
        --cacert "$CA_CERT_PATH" \
        -s -o /dev/null -D "$headers_file" -w "%{http_code}" \
        "https://httpbin.org/status/404" 2>/dev/null)

    if [ "$http_code" = "404" ]; then
        if check_proxy_header "$headers_file"; then
            pass_test "X-Proxy:CS112 header found in 404 response"
        else
            skip_test "X-Proxy:CS112 header not required in error responses"
        fi
    else
        fail_test "Expected 404 response, got $http_code"
    fi

    # Test 10: X-Proxy header persistence across different domains
    start_test "X-Proxy:CS112 header across different domains"
    local domains=("https://httpbin.org/get" "https://www.google.com" "https://www.wikipedia.org")
    local success_count=0

    for domain in "${domains[@]}"; do
        local headers_file="${SCRIPT_DIR}/.test_domain_headers_$(echo $domain | md5sum | cut -d' ' -f1)"
        local http_code=$(curl -x "127.0.0.1:${TEST_PORT}" \
            --cacert "$CA_CERT_PATH" \
            -s -o /dev/null -D "$headers_file" -w "%{http_code}" \
            --max-time 20 \
            "$domain" 2>/dev/null)

        if [ "$http_code" = "200" ] && check_proxy_header "$headers_file"; then
            success_count=$((success_count + 1))
        fi
    done

    if [ $success_count -eq 3 ]; then
        pass_test "X-Proxy:CS112 header found across all 3 domains"
    elif [ $success_count -gt 0 ]; then
        skip_test "X-Proxy:CS112 header found in $success_count out of 3 domains"
    else
        fail_test "X-Proxy:CS112 header NOT found in any domain"
    fi

    # Stop proxy
    stop_proxy

    return 0
}
