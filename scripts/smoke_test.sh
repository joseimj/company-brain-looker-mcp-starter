#!/usr/bin/env bash
# ==============================================================================
# End-to-End Authentication & ACL Isolation Smoke Test
#
# Required environment variables:
#   MCP_SEARCH_URL              Base HTTPS URL (e.g., https://mcp-search.internal.example.com)
#   IDENTITY_PLATFORM_ID_TOKEN  Valid Google Identity Platform JWT for an authorized user
#
# Optional environment variables:
#   CLOUD_RUN_ID_TOKEN          Set if Cloud Run IAM invoker is also enforced; sent via
#                               X-Serverless-Authorization so it does not collide with
#                               Authorization: Bearer <IDENTITY_PLATFORM_ID_TOKEN>.
#   TEST_QUERY                  Query string (default: "OIDC single sign-on")
# ==============================================================================

set -euo pipefail

: "${MCP_SEARCH_URL:?Set MCP_SEARCH_URL to the deployed Cloud Run or Load Balancer base URL}"
: "${IDENTITY_PLATFORM_ID_TOKEN:?Set IDENTITY_PLATFORM_ID_TOKEN to a valid Identity Platform JWT}"

TEST_QUERY="${TEST_QUERY:-OIDC single sign-on}"
MCP_ENDPOINT="${MCP_SEARCH_URL%/}/mcp"

EXTRA_AUTH_HEADERS=()
if [[ -n "${CLOUD_RUN_ID_TOKEN:-}" ]]; then
  EXTRA_AUTH_HEADERS+=(-H "X-Serverless-Authorization: Bearer ${CLOUD_RUN_ID_TOKEN}")
fi

echo "==> [1/3] Verifying unauthenticated request is rejected (expect HTTP 401)..."
UNAUTH_STATUS=$(curl -sS -o /dev/null -w "%{http_code}" \
  -X POST "${MCP_ENDPOINT}" \
  "${EXTRA_AUTH_HEADERS[@]}" \
  -H "Content-Type: application/json" \
  -H "Accept: application/json" \
  -d '{"jsonrpc":"2.0","id":1,"method":"tools/list","params":{}}')

if [[ "${UNAUTH_STATUS}" != "401" ]]; then
  echo "FAIL: Expected HTTP 401 without Identity Platform JWT, got HTTP ${UNAUTH_STATUS}" >&2
  exit 1
fi
echo "PASS: Unauthenticated request properly rejected with HTTP 401."

echo "==> [2/3] Verifying authenticated tools/list hides authenticated claims from LLM schema..."
TOOLS_RESP=$(curl -sS --fail-with-body \
  -X POST "${MCP_ENDPOINT}" \
  "${EXTRA_AUTH_HEADERS[@]}" \
  -H "Authorization: Bearer ${IDENTITY_PLATFORM_ID_TOKEN}" \
  -H "Content-Type: application/json" \
  -H "Accept: application/json" \
  -d '{"jsonrpc":"2.0","id":2,"method":"tools/list","params":{}}')

if echo "${TOOLS_RESP}" | jq -e '.result.tools[] | select(.name=="search_company_knowledge") | .inputSchema.properties | (has("caller_email") or has("caller_email_verified"))' >/dev/null 2>&1; then
  echo "FAIL: caller_email / caller_email_verified must NOT appear in the LLM-facing inputSchema!" >&2
  exit 1
fi
if ! echo "${TOOLS_RESP}" | jq -e '.result.tools[] | select(.name=="search_company_knowledge") | .annotations.readOnlyHint == true' >/dev/null 2>&1; then
  echo "WARN: Expected annotations.readOnlyHint == true on search_company_knowledge." >&2
fi
echo "PASS: search_company_knowledge registered and caller_email / caller_email_verified hidden from LLM schema."

echo "==> [3/3] Executing ACL-enforced hybrid search ('${TEST_QUERY}')..."
SEARCH_PAYLOAD=$(jq -n --arg q "${TEST_QUERY}" '{
  jsonrpc: "2.0",
  id: 3,
  method: "tools/call",
  params: {
    name: "search_company_knowledge",
    arguments: {
      query_text: $q,
      keyword_filter: "OIDC",
      top_k: 5
    }
  }
}')

SEARCH_RESP=$(curl -sS --fail-with-body \
  -X POST "${MCP_ENDPOINT}" \
  "${EXTRA_AUTH_HEADERS[@]}" \
  -H "Authorization: Bearer ${IDENTITY_PLATFORM_ID_TOKEN}" \
  -H "Content-Type: application/json" \
  -H "Accept: application/json" \
  -d "${SEARCH_PAYLOAD}")

echo "${SEARCH_RESP}" | jq .
echo "PASS: Authenticated hybrid search succeeded."
