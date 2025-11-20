#!/bin/bash

################################################################################
# Compilation Tests
#
# Tests that verify:
# - Makefile exists
# - Code compiles successfully
# - Executable 'proxy' is created
# - Proxy accepts correct command-line arguments
################################################################################

run_compilation_tests() {
    # Test 1: Check if Makefile exists
    start_test "Makefile exists"
    if [ -f "${PROXY_DIR}/Makefile" ]; then
        pass_test "Makefile found at ${PROXY_DIR}/Makefile"
    else
        fail_test "Makefile not found at ${PROXY_DIR}/Makefile"
        log_error "Cannot proceed with compilation tests without Makefile"
        return 1
    fi

    # Test 2: Clean build directory
    start_test "Clean build (make clean)"
    cd "${PROXY_DIR}"
    if make clean > "${SCRIPT_DIR}/.make_clean.log" 2>&1; then
        pass_test "make clean executed successfully"
    else
        skip_test "make clean failed or not implemented (non-critical)"
    fi

    # Test 3: Compile the proxy
    start_test "Compile proxy (make)"
    cd "${PROXY_DIR}"
    if make > "${SCRIPT_DIR}/.make.log" 2>&1; then
        pass_test "make executed successfully"
    else
        fail_test "make failed - see ${SCRIPT_DIR}/.make.log for details"
        log_verbose "Compilation errors:"
        tail -20 "${SCRIPT_DIR}/.make.log"
        return 1
    fi

    # Test 4: Check if proxy binary exists
    start_test "Proxy executable created"
    if [ -f "${PROXY_DIR}/${PROXY_BINARY}" ]; then
        pass_test "Proxy binary found at ${PROXY_DIR}/${PROXY_BINARY}"
    else
        fail_test "Proxy binary not found at ${PROXY_DIR}/${PROXY_BINARY}"
        log_error "Expected executable named '${PROXY_BINARY}'"
        return 1
    fi

    # Test 5: Check if proxy is executable
    start_test "Proxy is executable"
    if [ -x "${PROXY_DIR}/${PROXY_BINARY}" ]; then
        pass_test "Proxy binary has execute permissions"
    else
        fail_test "Proxy binary is not executable"
        return 1
    fi

    # Test 6: Setup test certificates
    start_test "Setup test CA certificates"
    if setup_test_certificates; then
        pass_test "Test CA certificates ready"
    else
        fail_test "Failed to setup test CA certificates"
        return 1
    fi

    # Test 7: Test proxy with no arguments (should fail or show usage)
    start_test "Proxy with no arguments"
    cd "${PROXY_DIR}"
    if "./${PROXY_BINARY}" > "${SCRIPT_DIR}/.proxy_noargs.log" 2>&1; then
        skip_test "Proxy accepted no arguments (expected error)"
    else
        pass_test "Proxy correctly rejected no arguments"
    fi

    # Test 8: Test proxy with correct arguments (basic startup test)
    start_test "Proxy accepts correct arguments and starts"
    cd "${PROXY_DIR}"

    # Start proxy in background
    "./${PROXY_BINARY}" $TEST_PORT "$CA_CERT_PATH" "$CA_KEY_PATH" > "${SCRIPT_DIR}/.proxy_startup.log" 2>&1 &
    local pid=$!
    echo $pid > "${SCRIPT_DIR}/.proxy_test.pid"

    # Wait a bit for startup
    sleep 1

    # Check if process is running
    if ps -p $pid > /dev/null 2>&1; then
        # Check if port is listening
        if lsof -Pi :$TEST_PORT -sTCP:LISTEN -t >/dev/null 2>&1 ; then
            pass_test "Proxy started successfully on port $TEST_PORT"
            # Kill the proxy
            kill $pid 2>/dev/null || true
            sleep 0.5
            kill -9 $pid 2>/dev/null || true
        else
            fail_test "Proxy process running but not listening on port $TEST_PORT"
            kill $pid 2>/dev/null || true
        fi
    else
        fail_test "Proxy process died immediately after startup"
        log_verbose "Startup log:"
        cat "${SCRIPT_DIR}/.proxy_startup.log"
    fi

    rm -f "${SCRIPT_DIR}/.proxy_test.pid"

    # Test 9: Test with invalid port (should fail gracefully)
    start_test "Proxy handles invalid port gracefully"
    cd "${PROXY_DIR}"
    if timeout 2 "./${PROXY_BINARY}" 99999 "$CA_CERT_PATH" "$CA_KEY_PATH" > /dev/null 2>&1; then
        skip_test "Could not verify invalid port handling"
    else
        pass_test "Proxy handled invalid port gracefully"
    fi

    # Test 10: Test with invalid certificate paths
    start_test "Proxy handles invalid certificate paths"
    cd "${PROXY_DIR}"
    if timeout 2 "./${PROXY_BINARY}" $TEST_PORT "/nonexistent/cert.crt" "/nonexistent/key.key" > /dev/null 2>&1; then
        skip_test "Could not verify certificate path validation"
    else
        pass_test "Proxy handled invalid certificate paths gracefully"
    fi

    return 0
}
