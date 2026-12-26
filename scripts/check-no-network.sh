#!/usr/bin/env bash
# Reframe promises that nothing leaves the phone. Fail if networking code appears.
set -euo pipefail
cd "$(dirname "$0")/.."

pattern='URLSession|URLRequest|NWConnection|NWPathMonitor|WKWebView|SFSafariViewController|CFSocket|CFStream|import (Network|CFNetwork|WebKit|MultipeerConnectivity|CloudKit)\b|https?://'

if grep -rnE --include='*.swift' "$pattern" App Packages/ReframeKit/Sources; then
  echo "::error::Networking code found. Reframe makes no network requests (NFR-07)."
  exit 1
fi
echo "No networking code found."
