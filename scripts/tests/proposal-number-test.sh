#!/bin/bash
# Offline regression tests for the Create Release PR flow:
#   - proposal numbering in scripts/create-release-pr.sh and in
#     determine_file_paths (scripts/orchestrate-release.sh): a new proposal is
#     numbered one past the larger of the highest proposals/NNN-*.json file
#     (upgrade or not) and the latest proposal id on chain; an existing
#     *-upgrade-<version>.json is reused; a failed chain read falls back to the
#     files with a warning;
#   - the self-merge in commit_and_push_pr: a merge the main ruleset refuses
#     (HTTP 405, code owner review pending) leaves the PR open, writes a job
#     summary notice and succeeds; any other merge error still fails.
#
# Nothing here touches the network or a remote. curl is replaced by a stub on
# PATH (create-release-pr.sh runs as a child process), and gh and git by shell
# functions; any call they do not expect fails the test.
#
# Usage: bash scripts/tests/proposal-number-test.sh
# SCRIPTS_DIR=<path> runs the cases against another copy of scripts/.

set -euo pipefail

REPO_ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
SCRIPTS_DIR="${SCRIPTS_DIR:-$REPO_ROOT/scripts}"
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

API="https://api.fixture.invalid"
SENTINEL="NEXT_STEP_REACHED"
PASSED=0
FAILED=0

FIXTURE_HEIGHT="12345000"
FIXTURE_NETWORK="xion-mainnet-1"
SHA=$(printf 'a%.0s' {1..64})
export DARWIN_AMD64_CHECKSUM="$SHA" DARWIN_ARM64_CHECKSUM="$SHA"
export LINUX_AMD64_CHECKSUM="$SHA" LINUX_ARM64_CHECKSUM="$SHA"

# ---------------------------------------------------------------------------
# curl stub on PATH. FIXTURE_CHAIN selects the gov endpoint's answer:
#   id:<n>   latest proposal id n      empty    no proposals on chain
#   down     transport failure         http500  server error (curl -f exits 22)
#   garbage  HTTP 200 with an HTML body
# ---------------------------------------------------------------------------
mkdir -p "$WORK/bin"
cat > "$WORK/bin/curl" <<'CURL'
#!/bin/bash
printf 'curl %s\n' "$*" >> "$STUB_LOG"
url=""
for arg in "$@"; do
  case "$arg" in http*) url="$arg" ;; esac
done
case "$url" in
  "$FIXTURE_API/cosmos/gov/v1/proposals?pagination.reverse=true&pagination.limit=1"*) ;;
  *)
    echo "UNEXPECTED_CALL curl $url" >> "$STUB_LOG"
    echo "stub: unexpected curl to $url" >&2
    exit 99
    ;;
esac
case "${FIXTURE_CHAIN:-}" in
  id:*) printf '{"proposals":[{"id":"%s","status":"PROPOSAL_STATUS_PASSED"}],"pagination":{"next_key":"x","total":"0"}}\n' "${FIXTURE_CHAIN#id:}" ;;
  empty) printf '{"proposals":[],"pagination":{"next_key":null,"total":"0"}}\n' ;;
  down) echo "curl: (6) Could not resolve host: api.fixture.invalid" >&2; exit 6 ;;
  http500) echo "curl: (22) The requested URL returned error: 500" >&2; exit 22 ;;
  garbage) printf '<!DOCTYPE html><html><body>oops</body></html>\n' ;;
  *) echo "UNEXPECTED_CALL curl without FIXTURE_CHAIN" >> "$STUB_LOG"; exit 99 ;;
esac
CURL
chmod +x "$WORK/bin/curl"

# gh and git stubs for commit_and_push_pr, sourced after the script under test.
cat > "$WORK/stubs.sh" <<'STUBS'
gh() {
  printf 'gh %s\n' "$*" >> "$STUB_LOG"
  local args="$*"
  case "$args" in
    "api -X PUT repos/"*"/pulls/57/merge"*)
      case "$FIXTURE_MERGE" in
        ok) echo '{"merged":true,"message":"Pull Request successfully merged"}'; return 0 ;;
        ruleset)
          printf '{"message":"Repository rule violations found\\n\\nWaiting on code owner review from burnt-labs/burnt-protocol.\\n\\n","documentation_url":"https://docs.github.com/rest/pulls/pulls#merge-a-pull-request","status":"405"}'
          printf 'gh: Repository rule violations found\n\nWaiting on code owner review from burnt-labs/burnt-protocol.\n\n (HTTP 405)\n' >&2
          return 1 ;;
        notmergeable)
          printf '{"message":"Pull Request is not mergeable","status":"405"}'
          printf 'gh: Pull Request is not mergeable (HTTP 405)\n' >&2
          return 1 ;;
        conflict)
          printf '{"message":"Head branch was modified. Review and try the merge again.","status":"409"}'
          printf 'gh: Head branch was modified. Review and try the merge again. (HTTP 409)\n' >&2
          return 1 ;;
      esac ;;
    "api -X DELETE repos/"*) return 0 ;;
    "api repos/"*"/git/refs/heads/"*" -X PATCH"*) echo '{}'; return 0 ;;
    "api repos/"*"/git/refs/heads/"*) echo "parentsha"; return 0 ;;
    "api repos/"*"/git/commits/parentsha"*) echo "basetree"; return 0 ;;
    "api repos/"*"/git/blobs"*) echo "blobsha"; return 0 ;;
    "api repos/"*"/git/trees"*) cat > /dev/null; echo "newtree"; return 0 ;;
    "api repos/"*"/git/commits"*) echo "newcommit"; return 0 ;;
    "pr list"*) echo "57"; return 0 ;;
    "pr edit"*) return 0 ;;
  esac
  echo "UNEXPECTED_CALL gh $args" >> "$STUB_LOG"
  echo "stub: unexpected gh call" >&2
  return 97
}

git() {
  case "${1:-}" in
    ls-remote) printf 'parentsha\trefs/heads/%s\n' "$BRANCH_NAME"; return 0 ;;
    rev-parse) echo "parentsha"; return 0 ;;
  esac
  echo "UNEXPECTED_CALL git $*" >> "$STUB_LOG"
  echo "stub: unexpected git call" >&2
  return 97
}
STUBS

# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------
pass() { PASSED=$((PASSED + 1)); echo "ok - $1"; }
fail() {
  FAILED=$((FAILED + 1))
  echo "not ok - $1: $2"
  if [ -f "$WORK/.last-output" ]; then sed 's/^/    | /' "$WORK/.last-output"; fi
}

# new_sandbox <name> [proposal file]...: a copy of the repository with the
# given proposals (or the repository's own proposals/ when none are named).
new_sandbox() {
  local name="$1" dir
  shift
  dir="$WORK/sandbox-$(printf '%s' "$name" | tr -c 'A-Za-z0-9' '-')"
  mkdir -p "$dir/.github/workflows" "$dir/proposals"
  cp -R "$SCRIPTS_DIR" "$dir/scripts"
  cp -R "$REPO_ROOT/.github/workflows/templates" "$dir/.github/workflows/"
  cp -R "$REPO_ROOT/releases" "$REPO_ROOT/release_notes" "$dir/"
  if [ $# -eq 0 ]; then
    cp "$REPO_ROOT"/proposals/*.json "$dir/proposals/"
  else
    local f
    for f in "$@"; do echo '{"messages":[],"title":"fixture"}' > "$dir/proposals/$f"; done
  fi
  echo "$dir"
}

# run_in <sandbox> <command...>: runs with the stub curl first on PATH.
# Sets CASE_STATUS; output in $WORK/.last-output, stub calls in $WORK/.stub-log.
run_in() {
  local dir="$1"
  shift
  : > "$WORK/.stub-log"
  CASE_STATUS=0
  (
    cd "$dir"
    export PATH="$WORK/bin:$PATH" STUB_LOG="$WORK/.stub-log" FIXTURE_API="$API"
    export FIXTURE_CHAIN="${FIXTURE_CHAIN:-}" NETWORK_NAME="$FIXTURE_NETWORK"
    "$@"
  ) > "$WORK/.last-output" 2>&1 || CASE_STATUS=$?
}

unexpected_calls() { grep -h 'UNEXPECTED_CALL' "$WORK/.stub-log" || true; }

# expect_create <name> <tag> <expected file> [--warn] [--no-api] -- <proposal files...>
# Runs create-release-pr.sh and checks the proposal number and file it wrote.
expect_create() {
  local name="$1" tag="$2" expected="$3" want_warn=false api="$API" dir num
  shift 3
  while [ "$1" != "--" ]; do
    case "$1" in --warn) want_warn=true ;; --no-api) api="" ;; esac
    shift
  done
  shift
  dir=$(new_sandbox "create $name" "$@")
  XION_API_URL="$api" run_in "$dir" env XION_API_URL="$api" ./scripts/create-release-pr.sh "$FIXTURE_HEIGHT" 1000000000uxion false "$tag"
  num=$(grep '^Proposal number:' "$WORK/.last-output" | sed 's/Proposal number: //' || true)
  local bad
  bad=$(unexpected_calls)
  if [ "$CASE_STATUS" -ne 0 ]; then
    fail "create-release-pr.sh: $name" "exit $CASE_STATUS"
  elif [ -n "$bad" ]; then
    fail "create-release-pr.sh: $name" "$bad"
  elif [ "proposals/$num-upgrade-${tag%%.*}.json" != "$expected" ] || [ ! -f "$dir/$expected" ]; then
    fail "create-release-pr.sh: $name" "wanted $expected, got proposal number '$num' ($(cd "$dir" && ls proposals | tr '\n' ' '))"
  elif [ "$(jq -r '.messages[0].plan.name' "$dir/$expected")" != "${tag%%.*}" ]; then
    fail "create-release-pr.sh: $name" "$expected is not the ${tag%%.*} upgrade proposal"
  elif [ "$want_warn" = true ] && ! grep -q 'WARNING' "$WORK/.last-output"; then
    fail "create-release-pr.sh: $name" "no warning for the unread chain"
  elif [ "$want_warn" = false ] && grep -q 'WARNING' "$WORK/.last-output"; then
    fail "create-release-pr.sh: $name" "unexpected warning"
  else
    pass "create-release-pr.sh: $name"
  fi
}

# expect_paths <name> <version> <expected file> [--warn] -- <proposal files...>
# Runs determine_file_paths from orchestrate-release.sh.
expect_paths() {
  local name="$1" version="$2" expected="$3" want_warn=false dir got
  shift 3
  while [ "$1" != "--" ]; do
    case "$1" in --warn) want_warn=true ;; esac
    shift
  done
  shift
  dir=$(new_sandbox "paths $name" "$@")
  run_in "$dir" env VERSION="$version" XION_API_URL="$API" bash -ec \
    'source ./scripts/orchestrate-release.sh; determine_file_paths; echo "PROPOSAL_FILE=$PROPOSAL_FILE"'
  got=$(grep '^PROPOSAL_FILE=' "$WORK/.last-output" | sed 's/^PROPOSAL_FILE=//' || true)
  local bad
  bad=$(unexpected_calls)
  if [ "$CASE_STATUS" -ne 0 ]; then
    fail "determine_file_paths: $name" "exit $CASE_STATUS"
  elif [ -n "$bad" ]; then
    fail "determine_file_paths: $name" "$bad"
  elif [ "$got" != "$expected" ]; then
    fail "determine_file_paths: $name" "wanted $expected, got '$got'"
  elif [ "$want_warn" = true ] && ! grep -q 'WARNING' "$WORK/.last-output"; then
    fail "determine_file_paths: $name" "no warning for the unread chain"
  else
    pass "determine_file_paths: $name"
  fi
}

echo "# Scripts under test: $SCRIPTS_DIR"

# ---------------------------------------------------------------------------
# Numbering
# ---------------------------------------------------------------------------
# Mainnet as of v35: a store-code proposal (68) after the last upgrade (67).
MAINNET_TAIL=(065-upgrade-v33.json 066-globalfee-add-verusd.json 067-upgrade-v34.json 068-store-one-way-swap-contract.json)

FIXTURE_CHAIN=id:68 expect_create "non-upgrade proposal holds the highest number" v35.0.0 proposals/069-upgrade-v35.json -- "${MAINNET_TAIL[@]}"
FIXTURE_CHAIN=id:68 expect_paths "non-upgrade proposal holds the highest number" v35 proposals/069-upgrade-v35.json -- "${MAINNET_TAIL[@]}"
FIXTURE_CHAIN=id:71 expect_create "chain ahead of the proposal files" v35.0.0 proposals/072-upgrade-v35.json -- "${MAINNET_TAIL[@]}"
FIXTURE_CHAIN=id:71 expect_paths "chain ahead of the proposal files" v35 proposals/072-upgrade-v35.json -- "${MAINNET_TAIL[@]}"
FIXTURE_CHAIN=id:60 expect_create "proposal files ahead of the chain" v35.0.0 proposals/069-upgrade-v35.json -- "${MAINNET_TAIL[@]}"
FIXTURE_CHAIN=empty expect_create "no proposals on chain" v35.0.0 proposals/069-upgrade-v35.json -- "${MAINNET_TAIL[@]}"
FIXTURE_CHAIN=down expect_create "chain unreachable falls back to the files" v35.0.0 proposals/069-upgrade-v35.json --warn -- "${MAINNET_TAIL[@]}"
FIXTURE_CHAIN=down expect_paths "chain unreachable falls back to the files" v35 proposals/069-upgrade-v35.json --warn -- "${MAINNET_TAIL[@]}"
FIXTURE_CHAIN=http500 expect_create "chain HTTP 500 falls back to the files" v35.0.0 proposals/069-upgrade-v35.json --warn -- "${MAINNET_TAIL[@]}"
FIXTURE_CHAIN=garbage expect_create "chain non-JSON body falls back to the files" v35.0.0 proposals/069-upgrade-v35.json --warn -- "${MAINNET_TAIL[@]}"
expect_create "no API URL numbers from the files" v35.0.0 proposals/069-upgrade-v35.json --warn --no-api -- "${MAINNET_TAIL[@]}"
FIXTURE_CHAIN=id:80 expect_create "existing upgrade file for the version is reused" v35.0.1 proposals/069-upgrade-v35.json -- "${MAINNET_TAIL[@]}" 069-upgrade-v35.json
FIXTURE_CHAIN=id:80 expect_paths "existing upgrade file for the version is reused" v35 proposals/069-upgrade-v35.json -- "${MAINNET_TAIL[@]}" 069-upgrade-v35.json
FIXTURE_CHAIN=id:0 expect_create "first proposal" v35.0.0 proposals/001-upgrade-v35.json -- README.json

# The repository's own proposals/, with the chain at the highest file. The
# expected number is read from the file names here, so adding a proposal does not
# fail this test, and v999 never matches an existing upgrade file.
REPO_MAX=$(find "$REPO_ROOT/proposals" -name '*.json' -exec basename {} \; | sed -nE 's/^0*([0-9]+)[-_].*/\1/p' | sort -n | tail -n 1)
REPO_NEXT=$(printf 'proposals/%03d-upgrade-v999.json' "$((REPO_MAX + 1))")
FIXTURE_CHAIN="id:$REPO_MAX" expect_create "this repository's proposals" v999.0.0 "$REPO_NEXT" --
FIXTURE_CHAIN="id:$REPO_MAX" expect_paths "this repository's proposals" v999 "$REPO_NEXT" --

# ---------------------------------------------------------------------------
# Self-merge of the release PR
# ---------------------------------------------------------------------------
# expect_merge <name> <FIXTURE_MERGE> <ok|fail>
expect_merge() {
  local name="$1" mode="$2" want="$3" dir summary bad
  dir=$(new_sandbox "merge $name" "${MAINNET_TAIL[@]}" 069-upgrade-v35.json)
  summary="$WORK/summary-$mode.md"
  : > "$summary"
  echo "fixture body" > "$dir/pr_body.md"
  run_in "$dir" env FIXTURE_MERGE="$mode" GITHUB_STEP_SUMMARY="$summary" \
    STUBS="$WORK/stubs.sh" SENTINEL="$SENTINEL" RELEASE_TAG=v35.0.1 VERSION=v35 \
    BRANCH_NAME=upgrade/v35.0.1 TARGET_BRANCH=main \
    PROPOSAL_FILE=proposals/069-upgrade-v35.json RELEASE_FILE=releases/v34.json \
    RELEASE_NOTES_FILE=release_notes/v34.md bash -ec \
    'source ./scripts/orchestrate-release.sh; source "$STUBS"; commit_and_push_pr; echo "$SENTINEL"'
  bad=$(unexpected_calls)
  if [ -n "$bad" ]; then
    fail "self-merge: $name" "$bad"
  elif [ "$want" = ok ]; then
    if [ "$CASE_STATUS" -ne 0 ] || ! grep -q "$SENTINEL" "$WORK/.last-output"; then
      fail "self-merge: $name" "exit $CASE_STATUS"
    elif [ "$mode" = ruleset ]; then
      if ! grep -q 'pull/57' "$summary" || ! grep -qi 'code owner review' "$summary"; then
        fail "self-merge: $name" "no job summary notice naming the PR and the pending review: $(cat "$summary")"
      elif grep -q 'gh api -X DELETE' "$WORK/.stub-log"; then
        fail "self-merge: $name" "deleted the branch of an unmerged PR"
      else
        pass "self-merge: $name"
      fi
    elif ! grep -q 'gh api -X DELETE' "$WORK/.stub-log"; then
      fail "self-merge: $name" "branch not deleted after the merge"
    else
      pass "self-merge: $name"
    fi
  else
    if [ "$CASE_STATUS" -eq 0 ] || grep -q "$SENTINEL" "$WORK/.last-output"; then
      fail "self-merge: $name" "succeeded on a merge error"
    elif [ -s "$summary" ]; then
      fail "self-merge: $name" "wrote a review notice for a non-ruleset failure"
    else
      pass "self-merge: $name"
    fi
  fi
}

expect_merge "ruleset refusal (HTTP 405, code owner review) leaves the PR open and succeeds" ruleset ok
expect_merge "merged PR deletes its branch" ok ok
expect_merge "unmergeable PR (HTTP 405, not mergeable) still fails" notmergeable fail
expect_merge "other merge error (HTTP 409) still fails" conflict fail

echo ""
echo "# $PASSED passed, $FAILED failed"
[ "$FAILED" -eq 0 ]
