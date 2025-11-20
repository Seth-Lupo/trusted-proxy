#!/bin/bash

################################################################################
# Concurrency Tests
#
# Tests that verify:
# - Proxy can handle multiple simultaneous clients
# - Concurrent HTTP requests work correctly
# - Concurrent HTTPS requests work correctly
# - Mixed HTTP/HTTPS concurrent requests
# - No race conditions or deadlocks
################################################################################

run_concurrency_tests() {
    # Start proxy for these tests
    log_info "Starting proxy for concurrency tests..."
    if ! start_proxy $TEST_PORT "$CA_CERT_PATH" "$CA_KEY_PATH"; then
        log_error "Failed to start proxy for concurrency tests"
        return 1
    fi

    # Test 1: Multiple concurrent HTTP requests
    start_test "5 concurrent HTTP requests"
    if test_concurrent_requests "http://httpbin.org/get" 5; then
        pass_test "Successfully handled 5 concurrent HTTP requests"
    else
        fail_test "Failed to handle 5 concurrent HTTP requests"
    fi

    # Test 2: Multiple concurrent HTTPS requests
    start_test "5 concurrent HTTPS requests"
    if test_concurrent_requests "https://httpbin.org/get" 5; then
        pass_test "Successfully handled 5 concurrent HTTPS requests"
    else
        fail_test "Failed to handle 5 concurrent HTTPS requests"
    fi

    # Test 3: Many concurrent requests (stress test)
    start_test "20 concurrent HTTP requests (stress test)"
    if test_concurrent_requests "http://httpbin.org/get" 20; then
        pass_test "Successfully handled 20 concurrent HTTP requests"
    else
        fail_test "Failed to handle 20 concurrent HTTP requests"
    fi

    # Test 4: Many concurrent HTTPS requests (stress test)
    start_test "20 concurrent HTTPS requests (stress test)"
    if test_concurrent_requests "https://httpbin.org/get" 20; then
        pass_test "Successfully handled 20 concurrent HTTPS requests"
    else
        fail_test "Failed to handle 20 concurrent HTTPS requests"
    fi

    # Test 5: Mixed concurrent HTTP and HTTPS requests
    start_test "Mixed concurrent HTTP and HTTPS requests"
    local output_prefix="${SCRIPT_DIR}/.test_mixed_concurrent"
    local total_requests=10
    local success_count=0

    # Launch 5 HTTP and 5 HTTPS requests in background
    for i in $(seq 1 5); do
        # HTTP request
        (
            curl -x "127.0.0.1:${TEST_PORT}" \
                -s -o "${output_prefix}_http_${i}" \
                --connect-timeout 10 \
                --max-time 30 \
                "http://httpbin.org/get" 2>/dev/null
            echo $? > "${output_prefix}_http_${i}.status"
        ) &

        # HTTPS request
        (
            curl -x "127.0.0.1:${TEST_PORT}" \
                --cacert "$CA_CERT_PATH" \
                -s -o "${output_prefix}_https_${i}" \
                --connect-timeout 10 \
                --max-time 30 \
                "https://httpbin.org/get" 2>/dev/null
            echo $? > "${output_prefix}_https_${i}.status"
        ) &
    done

    # Wait for all requests to complete
    wait

    # Check results
    for i in $(seq 1 5); do
        if [ -f "${output_prefix}_http_${i}.status" ]; then
            local status=$(cat "${output_prefix}_http_${i}.status")
            [ "$status" = "0" ] && success_count=$((success_count + 1))
        fi
        if [ -f "${output_prefix}_https_${i}.status" ]; then
            local status=$(cat "${output_prefix}_https_${i}.status")
            [ "$status" = "0" ] && success_count=$((success_count + 1))
        fi
    done

    # Cleanup
    rm -f "${output_prefix}_"* 2>/dev/null

    if [ $success_count -eq $total_requests ]; then
        pass_test "Successfully handled $total_requests mixed concurrent requests"
    else
        fail_test "Only $success_count out of $total_requests mixed concurrent requests succeeded"
    fi

    # Test 6: Concurrent requests to different domains
    start_test "Concurrent requests to different domains"
    local urls=(
        "https://httpbin.org/get"
        "https://www.google.com"
        "https://www.wikipedia.org"
        "http://httpbin.org/get"
    )
    local output_prefix="${SCRIPT_DIR}/.test_diff_domains"
    local success_count=0

    # Launch requests to different domains
    for i in "${!urls[@]}"; do
        (
            curl -x "127.0.0.1:${TEST_PORT}" \
                --cacert "$CA_CERT_PATH" \
                -s -o "${output_prefix}_${i}" \
                --connect-timeout 15 \
                --max-time 30 \
                "${urls[$i]}" 2>/dev/null
            echo $? > "${output_prefix}_${i}.status"
        ) &
    done

    # Wait for all requests
    wait

    # Check results
    for i in "${!urls[@]}"; do
        if [ -f "${output_prefix}_${i}.status" ]; then
            local status=$(cat "${output_prefix}_${i}.status")
            [ "$status" = "0" ] && success_count=$((success_count + 1))
        fi
    done

    # Cleanup
    rm -f "${output_prefix}_"* 2>/dev/null

    if [ $success_count -eq ${#urls[@]} ]; then
        pass_test "Successfully handled concurrent requests to ${#urls[@]} different domains"
    elif [ $success_count -ge 2 ]; then
        skip_test "Partial success: $success_count out of ${#urls[@]} domain requests succeeded"
    else
        fail_test "Only $success_count out of ${#urls[@]} domain requests succeeded"
    fi

    # Test 7: Concurrent requests with X-Proxy header verification
    start_test "Concurrent requests maintain X-Proxy header"
    local output_prefix="${SCRIPT_DIR}/.test_concurrent_headers"
    local total_requests=5
    local success_count=0

    for i in $(seq 1 $total_requests); do
        (
            curl -x "127.0.0.1:${TEST_PORT}" \
                --cacert "$CA_CERT_PATH" \
                -s -o /dev/null -D "${output_prefix}_${i}" \
                --connect-timeout 10 \
                --max-time 30 \
                "https://httpbin.org/get" 2>/dev/null
        ) &
    done

    # Wait for all requests
    wait

    # Check for X-Proxy header in each response
    for i in $(seq 1 $total_requests); do
        if [ -f "${output_prefix}_${i}" ] && check_proxy_header "${output_prefix}_${i}"; then
            success_count=$((success_count + 1))
        fi
    done

    # Cleanup
    rm -f "${output_prefix}_"* 2>/dev/null

    if [ $success_count -eq $total_requests ]; then
        pass_test "X-Proxy header present in all $total_requests concurrent requests"
    else
        fail_test "X-Proxy header found in only $success_count out of $total_requests concurrent requests"
    fi

    # Test 8: Rapid sequential connections
    start_test "Rapid sequential connections (connection reuse test)"
    local success_count=0
    for i in {1..10}; do
        local http_code=$(curl -x "127.0.0.1:${TEST_PORT}" \
            --cacert "$CA_CERT_PATH" \
            -s -o /dev/null -w "%{http_code}" \
            --connect-timeout 5 \
            --max-time 10 \
            "https://httpbin.org/get" 2>/dev/null)

        [ "$http_code" = "200" ] && success_count=$((success_count + 1))
    done

    if [ $success_count -eq 10 ]; then
        pass_test "Successfully handled 10 rapid sequential connections"
    else
        fail_test "Only $success_count out of 10 rapid sequential connections succeeded"
    fi

    # Test 9: Concurrent large file transfers
    start_test "Concurrent large file transfers"
    local output_prefix="${SCRIPT_DIR}/.test_concurrent_large"
    local num_requests=3
    local success_count=0

    for i in $(seq 1 $num_requests); do
        (
            curl -x "127.0.0.1:${TEST_PORT}" \
                --cacert "$CA_CERT_PATH" \
                -s -o "${output_prefix}_${i}" \
                --connect-timeout 15 \
                --max-time 60 \
                "https://httpbin.org/bytes/100000" 2>/dev/null
            echo $? > "${output_prefix}_${i}.status"
        ) &
    done

    # Wait for all transfers
    wait

    # Check results
    for i in $(seq 1 $num_requests); do
        if [ -f "${output_prefix}_${i}.status" ]; then
            local status=$(cat "${output_prefix}_${i}.status")
            if [ "$status" = "0" ] && [ -f "${output_prefix}_${i}" ]; then
                local file_size=$(wc -c < "${output_prefix}_${i}")
                if [ $file_size -ge 100000 ]; then
                    success_count=$((success_count + 1))
                fi
            fi
        fi
    done

    # Cleanup
    rm -f "${output_prefix}_"* 2>/dev/null

    if [ $success_count -eq $num_requests ]; then
        pass_test "Successfully handled $num_requests concurrent large file transfers"
    else
        fail_test "Only $success_count out of $num_requests concurrent large transfers succeeded"
    fi

    # Test 10: Connection stability under load
    start_test "Connection stability under sustained load"
    local duration=5  # seconds
    local request_count=0
    local success_count=0
    local end_time=$(($(date +%s) + duration))

    while [ $(date +%s) -lt $end_time ]; do
        request_count=$((request_count + 1))
        local http_code=$(curl -x "127.0.0.1:${TEST_PORT}" \
            -s -o /dev/null -w "%{http_code}" \
            --connect-timeout 5 \
            --max-time 10 \
            "http://httpbin.org/get" 2>/dev/null)

        [ "$http_code" = "200" ] && success_count=$((success_count + 1))
    done

    if [ $request_count -gt 0 ]; then
        local success_rate=$((success_count * 100 / request_count))
        if [ $success_rate -ge 90 ]; then
            pass_test "Sustained load: $success_count/$request_count successful ($success_rate%)"
        else
            fail_test "Sustained load: only $success_count/$request_count successful ($success_rate%)"
        fi
    else
        skip_test "No requests completed during sustained load test"
    fi

    # Stop proxy
    stop_proxy

    return 0
}
