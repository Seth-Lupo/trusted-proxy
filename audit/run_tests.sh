#!/bin/bash

################################################################################
# CS112 Final Project - HTTPS Proxy Comprehensive Test Suite
#
# This test suite validates the HTTPS proxy implementation based on the
# specification without looking at the implementation code.
#
# Usage: ./run_tests.sh [options]
#   Options:
#     --proxy-dir DIR     Directory containing proxy source code (default: ../.)
#     --verbose           Enable verbose output
#     --test CATEGORY     Run specific test category only
#     --skip-compile      Skip compilation tests
#     --help              Show this help message
#
################################################################################

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Test configuration
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROXY_DIR="${SCRIPT_DIR}/.."
PROXY_BINARY="proxy"
TEST_PORT=8888
CA_CERT_PATH="${SCRIPT_DIR}/test_ca.crt"
CA_KEY_PATH="${SCRIPT_DIR}/test_ca.key"
VERBOSE=0
SKIP_COMPILE=0
SPECIFIC_TEST=""

# Test results
TOTAL_TESTS=0
PASSED_TESTS=0
FAILED_TESTS=0
SKIPPED_TESTS=0

# Parse command line arguments
while [[ $# -gt 0 ]]; do
    case $1 in
        --proxy-dir)
            PROXY_DIR="$2"
            shift 2
            ;;
        --verbose)
            VERBOSE=1
            shift
            ;;
        --test)
            SPECIFIC_TEST="$2"
            shift 2
            ;;
        --skip-compile)
            SKIP_COMPILE=1
            shift
            ;;
        --help)
            grep "^#" "$0" | grep -v "^#!/" | sed 's/^# //'
            exit 0
            ;;
        *)
            echo "Unknown option: $1"
            exit 1
            ;;
    esac
done

# Utility functions
log_info() {
    echo -e "${BLUE}[INFO]${NC} $1"
}

log_success() {
    echo -e "${GREEN}[PASS]${NC} $1"
}

log_error() {
    echo -e "${RED}[FAIL]${NC} $1"
}

log_warning() {
    echo -e "${YELLOW}[WARN]${NC} $1"
}

log_verbose() {
    if [ $VERBOSE -eq 1 ]; then
        echo -e "${NC}[DEBUG]${NC} $1"
    fi
}

# Test framework functions
start_test() {
    TOTAL_TESTS=$((TOTAL_TESTS + 1))
    log_info "Test $TOTAL_TESTS: $1"
}

pass_test() {
    PASSED_TESTS=$((PASSED_TESTS + 1))
    log_success "$1"
}

fail_test() {
    FAILED_TESTS=$((FAILED_TESTS + 1))
    log_error "$1"
}

skip_test() {
    SKIPPED_TESTS=$((SKIPPED_TESTS + 1))
    log_warning "SKIPPED: $1"
}

# Cleanup function
cleanup() {
    log_info "Cleaning up..."

    # Kill any running proxy processes
    if [ -f "${SCRIPT_DIR}/.proxy.pid" ]; then
        PID=$(cat "${SCRIPT_DIR}/.proxy.pid")
        if ps -p $PID > /dev/null 2>&1; then
            kill $PID 2>/dev/null || true
            sleep 1
            kill -9 $PID 2>/dev/null || true
        fi
        rm -f "${SCRIPT_DIR}/.proxy.pid"
    fi

    # Kill any proxy processes on test port
    lsof -ti:${TEST_PORT} | xargs kill -9 2>/dev/null || true

    # Clean up temporary files
    rm -f "${SCRIPT_DIR}"/.test_* 2>/dev/null || true
}

# Set up cleanup trap
trap cleanup EXIT INT TERM

# Print header
echo "========================================================================"
echo "  CS112 Final Project - HTTPS Proxy Test Suite"
echo "========================================================================"
echo ""
log_info "Proxy directory: $PROXY_DIR"
log_info "Test port: $TEST_PORT"
echo ""

# Source test modules
source "${SCRIPT_DIR}/test_utils.sh"
source "${SCRIPT_DIR}/test_compilation.sh"
source "${SCRIPT_DIR}/test_http_basic.sh"
source "${SCRIPT_DIR}/test_https.sh"
source "${SCRIPT_DIR}/test_headers.sh"
source "${SCRIPT_DIR}/test_concurrency.sh"
source "${SCRIPT_DIR}/test_errors.sh"
source "${SCRIPT_DIR}/test_performance.sh"

# Run test categories
run_test_category() {
    local category=$1
    local test_function=$2

    if [ -n "$SPECIFIC_TEST" ] && [ "$SPECIFIC_TEST" != "$category" ]; then
        return
    fi

    echo ""
    echo "========================================================================"
    echo "  Running $category Tests"
    echo "========================================================================"
    echo ""

    $test_function
}

# Execute tests
if [ $SKIP_COMPILE -eq 0 ]; then
    run_test_category "Compilation" "run_compilation_tests"
fi

run_test_category "HTTP_Basic" "run_http_basic_tests"
run_test_category "HTTPS" "run_https_tests"
run_test_category "Headers" "run_header_tests"
run_test_category "Concurrency" "run_concurrency_tests"
run_test_category "Error_Handling" "run_error_tests"
run_test_category "Performance" "run_performance_tests"

# Print summary
echo ""
echo "========================================================================"
echo "  Test Summary"
echo "========================================================================"
echo ""
echo -e "Total Tests:   $TOTAL_TESTS"
echo -e "${GREEN}Passed Tests:  $PASSED_TESTS${NC}"
echo -e "${RED}Failed Tests:  $FAILED_TESTS${NC}"
echo -e "${YELLOW}Skipped Tests: $SKIPPED_TESTS${NC}"
echo ""

# Calculate success rate
if [ $TOTAL_TESTS -gt 0 ]; then
    SUCCESS_RATE=$((PASSED_TESTS * 100 / TOTAL_TESTS))
    echo "Success Rate: $SUCCESS_RATE%"
fi

echo ""

# Exit with appropriate code
if [ $FAILED_TESTS -eq 0 ]; then
    echo -e "${GREEN}All tests passed!${NC}"
    exit 0
else
    echo -e "${RED}Some tests failed!${NC}"
    exit 1
fi
