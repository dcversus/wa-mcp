#!/usr/bin/env bash
# Publishes wa-mcp@<version> to npm from the built CLI package.
# The workspace root stays private; this stages the real artifact:
# pack (bundled workspace deps) -> patch manifest to name "wa-mcp" ->
# attach README/LICENSE -> publish.
set -euo pipefail
cd "$(dirname "$0")/.."
source ~/.nvm/nvm.sh >/dev/null 2>&1 || true
nvm use 26 >/dev/null 2>&1 || true

# npm asks for the owner's security key on a web page. It waits for that
# approval only when it has a terminal; from an agent shell or a pipe it exits
# with EOTP and hides the link. So npm always runs under a pseudo-terminal, and
# the approval page opens in the browser as soon as npm prints its link.
# WAMCP_OPEN overrides the opener (for example WAMCP_OPEN=true to open nothing).
open_url() {
  if [ -n "${WAMCP_OPEN:-}" ]; then
    "$WAMCP_OPEN" "$1"
  elif command -v open >/dev/null 2>&1; then
    open "$1"
  elif command -v xdg-open >/dev/null 2>&1; then
    xdg-open "$1" >/dev/null 2>&1
  fi
}
with_pty() {
  if [ "$(uname)" = "Darwin" ]; then
    script -q /dev/null "$@"
  else
    script -qec "$(printf '%q ' "$@")" /dev/null
  fi
}
publish_with_browser() {
  local line opened="" status
  set +e
  with_pty "$@" 2>&1 | while IFS= read -r line; do
    printf '%s\n' "$line"
    if [ -z "$opened" ] && [[ "$line" =~ (https://www\.npmjs\.com/auth/cli/[A-Za-z0-9-]+) ]]; then
      opened=1
      echo "opening the npm approval page in your browser: approve it with your security key" >&2
      open_url "${BASH_REMATCH[1]}" || echo "could not open a browser: open the link above yourself" >&2
    fi
  done
  status=${PIPESTATUS[0]}
  set -e
  return "$status"
}
if [ "${WAMCP_PUBLISH_SELFTEST:-0}" = "1" ]; then
  # exercises the terminal and browser handling with a stand-in for npm
  publish_with_browser "$@"
  exit $?
fi

version=$(node -p "require('./packages/cli/package.json').version")

# a release is cut from merged main only (AGENTS.md "Versioning and releasing")
if [ "${WAMCP_NO_PUBLISH:-0}" != "1" ]; then
  git fetch -q origin main
  if [ -n "$(git status --porcelain)" ] || [ "$(git rev-parse HEAD)" != "$(git rev-parse origin/main)" ]; then
    echo "refusing to publish: check out a clean origin/main first" >&2
    exit 1
  fi
fi

stage=$(mktemp -d /tmp/wa-mcp-publish.XXXXXX)
trap 'rm -rf "$stage"' EXIT

pnpm run -r build >/dev/null
(cd packages/cli && pnpm pack --pack-destination "$stage" >/dev/null)
tar -xzf "$stage/wa-mcp-cli-${version}.tgz" -C "$stage"
node - "$stage/package/package.json" "$version" <<'NODE'
const fs = require("fs");
const [path, version] = process.argv.slice(2);
const d = JSON.parse(fs.readFileSync(path, "utf8"));
d.name = "wa-mcp";
delete d.private;
d.description = "WhatsApp as a local MCP server — one daemon, 77 tools, six agent adapters (Claude Code, Claude Desktop, Codex, Pi, Grok, Antigravity), web UI, voice notes as /voice dictation";
d.keywords = ["whatsapp","mcp","mcp-server","claude","ai","baileys","chat","agent","claude-code","model-context-protocol"];
d.repository = { type: "git", url: "git+https://github.com/dcversus/wa-mcp.git" };
d.homepage = "https://github.com/dcversus/wa-mcp#readme";
d.bugs = { url: "https://github.com/dcversus/wa-mcp/issues" };
d.license = "MIT";
d.engines = { node: ">=26.0.0" };
fs.writeFileSync(path, JSON.stringify(d, null, 2) + "\n");
NODE
cp README.md LICENSE "$stage/package/"
(cd "$stage" && tar -czf "wa-mcp-${version}.tgz" package)
echo "staged: $stage/wa-mcp-${version}.tgz ($(tar -tzf "$stage/wa-mcp-${version}.tgz" | wc -l | tr -d ' ') files)"
if [ "${WAMCP_NO_PUBLISH:-0}" = "1" ]; then
  echo "staging only (WAMCP_NO_PUBLISH=1); artifact kept at: $stage/wa-mcp-${version}.tgz"
  trap - EXIT
  exit 0
fi
publish_with_browser npm publish "$stage/wa-mcp-${version}.tgz" --access public "$@"
git tag "v${version}"
git push origin "v${version}"
# release notes are this version's CHANGELOG section
awk -v head="## ${version}" '$0 == head || index($0, head " ") == 1 { found = 1; next } found && /^## / { exit } found' \
  CHANGELOG.md >"$stage/notes.md"
gh release create "v${version}" --repo dcversus/wa-mcp --verify-tag --title "wa-mcp ${version}" \
  --notes-file "$stage/notes.md"
