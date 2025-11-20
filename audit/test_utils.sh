#!/bin/bash

################################################################################
# Test Utilities - Common helper functions for all tests
################################################################################

# Start the proxy server
start_proxy() {
    local port=$1
    local ca_cert=$2
    local ca_key=$3

    log_verbose "Starting proxy on port $port"

    # Check if proxy binary exists
    if [ ! -f "${PROXY_DIR}/${PROXY_BINARY}" ]; then
        log_error "Proxy binary not found at ${PROXY_DIR}/${PROXY_BINARY}"
        return 1
    fi

    # Check if port is available
    if lsof -Pi :$port -sTCP:LISTEN -t >/dev/null 2>&1 ; then
        log_error "Port $port is already in use"
        return 1
    fi

    # Start proxy in background
    cd "${PROXY_DIR}"
    "./${PROXY_BINARY}" $port "$ca_cert" "$ca_key" > "${SCRIPT_DIR}/.proxy.log" 2>&1 &
    local pid=$!
    echo $pid > "${SCRIPT_DIR}/.proxy.pid"

    # Wait for proxy to start
    local count=0
    while [ $count -lt 30 ]; do
        if lsof -Pi :$port -sTCP:LISTEN -t >/dev/null 2>&1 ; then
            log_verbose "Proxy started successfully (PID: $pid)"
            return 0
        fi
        sleep 0.1
        count=$((count + 1))

        # Check if process died
        if ! ps -p $pid > /dev/null 2>&1; then
            log_error "Proxy process died during startup"
            if [ -f "${SCRIPT_DIR}/.proxy.log" ]; then
                log_verbose "Proxy log:"
                cat "${SCRIPT_DIR}/.proxy.log"
            fi
            return 1
        fi
    done

    log_error "Proxy failed to start within timeout"
    return 1
}

# Stop the proxy server
stop_proxy() {
    log_verbose "Stopping proxy"

    if [ -f "${SCRIPT_DIR}/.proxy.pid" ]; then
        local pid=$(cat "${SCRIPT_DIR}/.proxy.pid")
        if ps -p $pid > /dev/null 2>&1; then
            kill $pid 2>/dev/null || true
            sleep 0.5

            # Force kill if still running
            if ps -p $pid > /dev/null 2>&1; then
                kill -9 $pid 2>/dev/null || true
            fi
        fi
        rm -f "${SCRIPT_DIR}/.proxy.pid"
    fi

    # Also kill any processes on the test port
    lsof -ti:${TEST_PORT} | xargs kill -9 2>/dev/null || true
}

# Test HTTP request through proxy
test_http_request() {
    local url=$1
    local expected_status=${2:-200}
    local output_file="${SCRIPT_DIR}/.test_http_output"

    # Make request through proxy
    local http_code=$(curl -x "127.0.0.1:${TEST_PORT}" \
        -s -o "$output_file" -w "%{http_code}" \
        --connect-timeout 10 \
        --max-time 30 \
        "$url" 2>/dev/null)

    if [ "$http_code" = "$expected_status" ]; then
        return 0
    else
        log_verbose "Expected status $expected_status, got $http_code"
        return 1
    fi
}

# Test HTTPS request through proxy
test_https_request() {
    local url=$1
    local expected_status=${2:-200}
    local output_file="${SCRIPT_DIR}/.test_https_output"
    local headers_file="${SCRIPT_DIR}/.test_https_headers"

    # Make request through proxy with CA cert
    local http_code=$(curl -x "127.0.0.1:${TEST_PORT}" \
        --cacert "$CA_CERT_PATH" \
        -s -o "$output_file" -D "$headers_file" -w "%{http_code}" \
        --connect-timeout 10 \
        --max-time 30 \
        "$url" 2>/dev/null)

    if [ "$http_code" = "$expected_status" ]; then
        return 0
    else
        log_verbose "Expected status $expected_status, got $http_code"
        return 1
    fi
}

# Check if X-Proxy header is present
check_proxy_header() {
    local headers_file=$1

    if [ ! -f "$headers_file" ]; then
        log_verbose "Headers file not found: $headers_file"
        return 1
    fi

    if grep -qi "X-Proxy:.*CS112" "$headers_file"; then
        return 0
    else
        log_verbose "X-Proxy:CS112 header not found in response"
        log_verbose "Headers:"
        cat "$headers_file"
        return 1
    fi
}

# Create test CA certificates if they don't exist
setup_test_certificates() {
    if [ -f "$CA_CERT_PATH" ] && [ -f "$CA_KEY_PATH" ]; then
        log_verbose "Test certificates already exist"
        return 0
    fi

    log_info "Creating test CA certificates..."

    # Check if we can use the provided certificates
    if [ -f "/comp/112/uploads/proxyCrts.zip" ]; then
        cd "${SCRIPT_DIR}"
        unzip -o /comp/112/uploads/proxyCrts.zip
        cp proxy_ca.crt test_ca.crt
        cp proxy_ca.key test_ca.key
        return 0
    fi

    # Otherwise create self-signed certificates
    openssl req -x509 -newkey rsa:2048 -keyout "$CA_KEY_PATH" -out "$CA_CERT_PATH" \
        -days 365 -nodes -subj "/C=US/ST=Test/L=Test/O=CS112/CN=CS112 Test CA" \
        2>/dev/null

    if [ $? -eq 0 ]; then
        log_verbose "Test certificates created successfully"
        return 0
    else
        log_error "Failed to create test certificates"
        return 1
    fi
}

# Wait for proxy to be ready
wait_for_proxy() {
    local port=$1
    local timeout=${2:-10}
    local count=0

    while [ $count -lt $((timeout * 10)) ]; do
        if lsof -Pi :$port -sTCP:LISTEN -t >/dev/null 2>&1 ; then
            return 0
        fi
        sleep 0.1
        count=$((count + 1))
    done

    return 1
}

# Create a simple test HTTP server
start_test_http_server() {
    local port=$1

    # Check if Python is available
    if command -v python3 &> /dev/null; then
        cd "${SCRIPT_DIR}"
        python3 -m http.server $port > /dev/null 2>&1 &
        local pid=$!
        echo $pid > "${SCRIPT_DIR}/.test_server.pid"

        # Wait for server to start
        sleep 1

        if ps -p $pid > /dev/null 2>&1; then
            log_verbose "Test HTTP server started on port $port (PID: $pid)"
            return 0
        fi
    fi

    return 1
}

# Stop test HTTP server
stop_test_http_server() {
    if [ -f "${SCRIPT_DIR}/.test_server.pid" ]; then
        local pid=$(cat "${SCRIPT_DIR}/.test_server.pid")
        if ps -p $pid > /dev/null 2>&1; then
            kill $pid 2>/dev/null || true
        fi
        rm -f "${SCRIPT_DIR}/.test_server.pid"
    fi
}

# Measure request time
measure_request_time() {
    local url=$1
    local use_proxy=${2:-0}

    local start_time=$(date +%s%N)

    if [ $use_proxy -eq 1 ]; then
        curl -x "127.0.0.1:${TEST_PORT}" \
            --cacert "$CA_CERT_PATH" \
            -s -o /dev/null \
            --connect-timeout 10 \
            --max-time 30 \
            "$url" 2>/dev/null
    else
        curl -s -o /dev/null \
            --connect-timeout 10 \
            --max-time 30 \
            "$url" 2>/dev/null
    fi

    local end_time=$(date +%s%N)
    local duration=$(( (end_time - start_time) / 1000000 )) # Convert to milliseconds

    echo $duration
}

# Test concurrent requests
test_concurrent_requests() {
    local url=$1
    local num_requests=$2
    local output_prefix="${SCRIPT_DIR}/.test_concurrent"

    # Launch requests in background
    for i in $(seq 1 $num_requests); do
        (
            curl -x "127.0.0.1:${TEST_PORT}" \
                --cacert "$CA_CERT_PATH" \
                -s -o "${output_prefix}_${i}" \
                --connect-timeout 10 \
                --max-time 30 \
                "$url" 2>/dev/null
            echo $? > "${output_prefix}_${i}.status"
        ) &
    done

    # Wait for all requests to complete
    wait

    # Check results
    local success_count=0
    for i in $(seq 1 $num_requests); do
        if [ -f "${output_prefix}_${i}.status" ]; then
            local status=$(cat "${output_prefix}_${i}.status")
            if [ "$status" = "0" ]; then
                success_count=$((success_count + 1))
            fi
        fi
    done

    # Cleanup
    rm -f "${output_prefix}_"* 2>/dev/null

    if [ $success_count -eq $num_requests ]; then
        return 0
    else
        log_verbose "Only $success_count out of $num_requests concurrent requests succeeded"
        return 1
    fi
}

# Check if command exists
command_exists() {
    command -v "$1" >/dev/null 2>&1
}

# Get random available port
get_random_port() {
    python3 -c 'import socket; s=socket.socket(); s.bind(("", 0)); print(s.getsockname()[1]); s.close()'
}
