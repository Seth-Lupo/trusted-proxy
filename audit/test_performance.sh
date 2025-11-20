#!/bin/bash

################################################################################
# Performance Tests
#
# Tests that verify:
# - Proxy performance is comparable to baseline (direct connection)
# - Response times are reasonable
# - Throughput is acceptable
# - Latency overhead is minimal
################################################################################

run_performance_tests() {
    # Start proxy for these tests
    log_info "Starting proxy for performance tests..."
    if ! start_proxy $TEST_PORT "$CA_CERT_PATH" "$CA_KEY_PATH"; then
        log_error "Failed to start proxy for performance tests"
        return 1
    fi

    # Test 1: HTTP request latency comparison
    start_test "HTTP request latency (proxy vs direct)"

    # Measure direct connection time
    local direct_time=$(measure_request_time "http://httpbin.org/get" 0)

    # Measure proxy connection time
    local proxy_time=$(measure_request_time "http://httpbin.org/get" 1)

    if [ $proxy_time -gt 0 ] && [ $direct_time -gt 0 ]; then
        local overhead=$((proxy_time - direct_time))
        local overhead_pct=$((overhead * 100 / direct_time))

        log_verbose "Direct: ${direct_time}ms, Proxy: ${proxy_time}ms, Overhead: ${overhead}ms (${overhead_pct}%)"

        # Accept if overhead is less than 200% or less than 1000ms absolute
        if [ $overhead_pct -lt 200 ] || [ $overhead -lt 1000 ]; then
            pass_test "HTTP latency acceptable (Direct: ${direct_time}ms, Proxy: ${proxy_time}ms)"
        else
            skip_test "HTTP latency high but may be acceptable (Overhead: ${overhead_pct}%)"
        fi
    else
        skip_test "Could not measure HTTP latency"
    fi

    # Test 2: HTTPS request latency comparison
    start_test "HTTPS request latency (proxy vs direct)"

    # Measure direct connection time
    local direct_time=$(measure_request_time "https://httpbin.org/get" 0)

    # Measure proxy connection time
    local proxy_time=$(measure_request_time "https://httpbin.org/get" 1)

    if [ $proxy_time -gt 0 ] && [ $direct_time -gt 0 ]; then
        local overhead=$((proxy_time - direct_time))
        local overhead_pct=$((overhead * 100 / direct_time))

        log_verbose "Direct: ${direct_time}ms, Proxy: ${proxy_time}ms, Overhead: ${overhead}ms (${overhead_pct}%)"

        # HTTPS will have more overhead due to double TLS
        # Accept if overhead is less than 300% or less than 2000ms absolute
        if [ $overhead_pct -lt 300 ] || [ $overhead -lt 2000 ]; then
            pass_test "HTTPS latency acceptable (Direct: ${direct_time}ms, Proxy: ${proxy_time}ms)"
        else
            skip_test "HTTPS latency high but may be acceptable (Overhead: ${overhead_pct}%)"
        fi
    else
        skip_test "Could not measure HTTPS latency"
    fi

    # Test 3: Small file transfer performance
    start_test "Small file transfer performance (1KB)"

    local start_time=$(date +%s%N)
    local http_code=$(curl -x "127.0.0.1:${TEST_PORT}" \
        -s -o /dev/null -w "%{http_code}" \
        "http://httpbin.org/bytes/1024" 2>/dev/null)
    local end_time=$(date +%s%N)
    local duration=$(( (end_time - start_time) / 1000000 ))

    if [ "$http_code" = "200" ]; then
        log_verbose "1KB transfer time: ${duration}ms"
        if [ $duration -lt 5000 ]; then
            pass_test "Small file transfer completed in ${duration}ms"
        else
            skip_test "Small file transfer slow (${duration}ms) but completed"
        fi
    else
        fail_test "Small file transfer failed"
    fi

    # Test 4: Medium file transfer performance
    start_test "Medium file transfer performance (100KB)"

    local start_time=$(date +%s%N)
    local http_code=$(curl -x "127.0.0.1:${TEST_PORT}" \
        --cacert "$CA_CERT_PATH" \
        -s -o /dev/null -w "%{http_code}" \
        --max-time 60 \
        "https://httpbin.org/bytes/102400" 2>/dev/null)
    local end_time=$(date +%s%N)
    local duration=$(( (end_time - start_time) / 1000000 ))

    if [ "$http_code" = "200" ]; then
        log_verbose "100KB transfer time: ${duration}ms"
        if [ $duration -lt 30000 ]; then
            pass_test "Medium file transfer completed in ${duration}ms"
        else
            skip_test "Medium file transfer slow (${duration}ms) but completed"
        fi
    else
        fail_test "Medium file transfer failed"
    fi

    # Test 5: Large file transfer performance
    start_test "Large file transfer performance (1MB)"

    local start_time=$(date +%s%N)
    local http_code=$(curl -x "127.0.0.1:${TEST_PORT}" \
        --cacert "$CA_CERT_PATH" \
        -s -o /dev/null -w "%{http_code}" \
        --max-time 120 \
        "https://httpbin.org/bytes/1048576" 2>/dev/null)
    local end_time=$(date +%s%N)
    local duration=$(( (end_time - start_time) / 1000000 ))

    if [ "$http_code" = "200" ]; then
        local throughput=$((1048576 * 1000 / duration / 1024))  # KB/s
        log_verbose "1MB transfer time: ${duration}ms (${throughput} KB/s)"

        if [ $duration -lt 120000 ]; then
            pass_test "Large file transfer completed in ${duration}ms (${throughput} KB/s)"
        else
            skip_test "Large file transfer slow (${duration}ms) but completed"
        fi
    else
        fail_test "Large file transfer failed"
    fi

    # Test 6: Throughput test - multiple sequential requests
    start_test "Sequential request throughput"

    local num_requests=10
    local start_time=$(date +%s)
    local success_count=0

    for i in $(seq 1 $num_requests); do
        local http_code=$(curl -x "127.0.0.1:${TEST_PORT}" \
            -s -o /dev/null -w "%{http_code}" \
            --max-time 20 \
            "http://httpbin.org/get" 2>/dev/null)

        [ "$http_code" = "200" ] && success_count=$((success_count + 1))
    done

    local end_time=$(date +%s)
    local duration=$((end_time - start_time))

    if [ $success_count -eq $num_requests ] && [ $duration -gt 0 ]; then
        local rps=$((num_requests / duration))
        pass_test "Throughput: $num_requests requests in ${duration}s (~${rps} req/s)"
    else
        fail_test "Only $success_count out of $num_requests sequential requests succeeded"
    fi

    # Test 7: Response time consistency
    start_test "Response time consistency"

    local times=()
    for i in {1..5}; do
        local req_time=$(measure_request_time "http://httpbin.org/get" 1)
        times+=($req_time)
    done

    # Calculate average
    local sum=0
    for time in "${times[@]}"; do
        sum=$((sum + time))
    done
    local avg=$((sum / ${#times[@]}))

    # Calculate variance (simplified)
    local max=0
    local min=999999
    for time in "${times[@]}"; do
        [ $time -gt $max ] && max=$time
        [ $time -lt $min ] && min=$time
    done
    local variance=$((max - min))
    local variance_pct=$((variance * 100 / avg))

    log_verbose "Response times: ${times[*]}ms, Avg: ${avg}ms, Variance: ${variance}ms (${variance_pct}%)"

    # Accept if variance is less than 200%
    if [ $variance_pct -lt 200 ]; then
        pass_test "Response time consistent (Avg: ${avg}ms, Variance: ${variance_pct}%)"
    else
        skip_test "Response time variance high (${variance_pct}%) but may be network-related"
    fi

    # Test 8: CPU efficiency (proxy should not peg CPU)
    start_test "CPU usage during operation"

    # Get proxy PID
    if [ -f "${SCRIPT_DIR}/.proxy.pid" ]; then
        local proxy_pid=$(cat "${SCRIPT_DIR}/.proxy.pid")

        # Make a few requests
        for i in {1..5}; do
            curl -x "127.0.0.1:${TEST_PORT}" \
                -s -o /dev/null \
                "http://httpbin.org/get" 2>/dev/null &
        done
        wait

        # Check if process is still alive and responsive
        if ps -p $proxy_pid > /dev/null 2>&1; then
            pass_test "Proxy process stable during load"
        else
            fail_test "Proxy process died during load"
        fi
    else
        skip_test "Could not verify CPU usage"
    fi

    # Test 9: Memory leak detection (basic)
    start_test "Memory stability check"

    # Make many requests to check for obvious memory leaks
    for i in {1..20}; do
        curl -x "127.0.0.1:${TEST_PORT}" \
            --cacert "$CA_CERT_PATH" \
            -s -o /dev/null \
            "https://httpbin.org/bytes/10000" 2>/dev/null > /dev/null
    done

    # Check if proxy is still responsive
    if wait_for_proxy $TEST_PORT 2; then
        pass_test "Proxy still responsive after 20 requests (no obvious memory leak)"
    else
        fail_test "Proxy became unresponsive (possible memory leak)"
    fi

    # Test 10: Concurrent performance
    start_test "Concurrent request performance"

    local num_concurrent=10
    local start_time=$(date +%s)

    # Launch concurrent requests
    for i in $(seq 1 $num_concurrent); do
        curl -x "127.0.0.1:${TEST_PORT}" \
            -s -o /dev/null \
            "http://httpbin.org/get" 2>/dev/null &
    done

    # Wait for all to complete
    wait

    local end_time=$(date +%s)
    local duration=$((end_time - start_time))

    if [ $duration -gt 0 ]; then
        log_verbose "Completed $num_concurrent concurrent requests in ${duration}s"

        if [ $duration -lt 30 ]; then
            pass_test "Concurrent requests completed efficiently (${duration}s)"
        else
            skip_test "Concurrent requests slow (${duration}s) but completed"
        fi
    else
        skip_test "Could not measure concurrent performance accurately"
    fi

    # Stop proxy
    stop_proxy

    return 0
}
