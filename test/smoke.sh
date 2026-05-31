#!/usr/bin/env bash
# End-to-end smoke test for the stdio MCP server.
# Drives the built `turnstile` binary with a fixed JSON-RPC conversation and
# asserts the responses. Exits non-zero on any mismatch.
set -euo pipefail

BIN="${1:-./.lake/build/bin/turnstile}"
if [[ ! -x "$BIN" ]]; then
  echo "smoke: binary not found at $BIN (run 'lake build' first)" >&2
  exit 2
fi

out=$(printf '%s\n' \
  '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"smoke","version":"0"}}}' \
  '{"jsonrpc":"2.0","method":"notifications/initialized"}' \
  '' \
  '{"jsonrpc":"2.0","id":2,"method":"tools/list"}' \
  '{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"greet","arguments":{"name":"Lean"}}}' \
  '{"jsonrpc":"2.0","id":4,"method":"ping"}' \
  '{"jsonrpc":"2.0","id":5,"method":"tools/call","params":{"name":"greet","arguments":{"name":123}}}' \
  '{"jsonrpc":"2.0","id":6,"method":"tools/call","params":{"name":"nope"}}' \
  '{"jsonrpc":"2.0","id":7,"method":"frobnicate"}' \
  '{"jsonrpc":"2.0","id":8,"method":"resources/list"}' \
  '{"jsonrpc":"2.0","id":9,"method":"resources/read","params":{"uri":"turnstile://manual"}}' \
  '{"jsonrpc":"2.0","id":10,"method":"prompts/list"}' \
  '{"jsonrpc":"2.0","id":11,"method":"prompts/get","params":{"name":"greet-someone"}}' \
  '{not valid json}' \
  | "$BIN")

fail() {
  echo "SMOKE FAIL: $1" >&2
  echo "--- server output ---" >&2
  echo "$out" >&2
  exit 1
}
has() { echo "$out" | grep -qF "$1" || fail "expected to find: $1"; }

# initialize echoes the protocol version, advertises tools, identifies itself
has '"protocolVersion":"2025-06-18"'
has '"serverInfo":{"name":"turnstile"'
# tools/list exposes greet with a derived input schema
has '"name":"greet"'
has '"inputSchema"'
# tools/call greet runs the typed handler
has 'Hello, Lean!'
# ping returns an empty result
has '"id":4,"jsonrpc":"2.0","result":{}}'
# ill-typed args are rejected at the boundary as an error result
has '"isError":true'
# unknown tool and unknown method get the right JSON-RPC error codes
has '"code":-32602'   # invalid params (unknown tool)
has '"code":-32601'   # method not found
# malformed JSON yields a parse error with null id
has '"code":-32700'
# initialize advertises resources + prompts capabilities (the demo has both)
has '"resources":{}'
has '"prompts":{}'
# resources/list + resources/read serve the registered resource
has '"uri":"turnstile://manual"'
has 'Turnstile demo'
# prompts/list + prompts/get serve the registered prompt
has '"name":"greet-someone"'
has 'Greet someone by name'

# The notification and the blank line must produce NO response: ids 1..11 plus
# the parse-error (id null) = 12 response lines exactly.
n=$(echo "$out" | grep -c '"jsonrpc"')
[[ "$n" -eq 12 ]] || fail "expected 12 responses (notification + blank line silent), got $n"

echo "SMOKE OK — $n responses, all assertions passed"
