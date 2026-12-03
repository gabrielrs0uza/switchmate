#!/usr/bin/env bash
set -euo pipefail

# Prints the release notes of one version as a small, self-contained HTML page for Sparkle's
# update dialog. It follows the system font and light/dark appearance, so the notes look like
# part of the dialog instead of an embedded web page.
#
# Usage: scripts/release-notes-html.sh <version> [notes-file]
#
#   notes-file   .html/.htm: used as the page body as is.
#                anything else: Markdown-style text. "# " and "## " lines become headings,
#                "- ", "* " and "+ " lines become bullets, other lines become paragraphs,
#                **bold** and `code` are kept. Everything else is escaped.
#   (none)       Bullets from the commit subjects since the previous tag, without
#                conventional-commit prefixes and release chores.

VERSION="${1:?usage: release-notes-html.sh <version> [notes-file]}"
NOTES_FILE="${2:-}"
ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"

markdown_to_html() {
  awk '
    function esc(s) { gsub(/&/, "\\&amp;", s); gsub(/</, "\\&lt;", s); gsub(/>/, "\\&gt;", s); return s }
    function inline(s) {
      s = esc(s)
      while (match(s, /\*\*[^*]+\*\*/)) s = substr(s, 1, RSTART - 1) "<strong>" substr(s, RSTART + 2, RLENGTH - 4) "</strong>" substr(s, RSTART + RLENGTH)
      while (match(s, /`[^`]+`/)) s = substr(s, 1, RSTART - 1) "<code>" substr(s, RSTART + 1, RLENGTH - 2) "</code>" substr(s, RSTART + RLENGTH)
      return s
    }
    function flush_paragraph() { if (para != "") { print "<p>" inline(para) "</p>"; para = "" } }
    function close_list() { if (in_list) { print "</ul>"; in_list = 0 } }
    {
      line = $0
      sub(/[ \t\r]+$/, "", line)
      if (line ~ /^[ \t]*$/) { flush_paragraph(); close_list(); next }
      if (line ~ /^#+[ \t]/) {
        flush_paragraph(); close_list()
        level = match(line, /[^#]/) - 1
        text = line; sub(/^#+[ \t]+/, "", text)
        tag = level <= 2 ? "h2" : "h3"
        print "<" tag ">" inline(text) "</" tag ">"
        next
      }
      if (line ~ /^[ \t]*[-*+][ \t]+/) {
        flush_paragraph()
        if (!in_list) { print "<ul>"; in_list = 1 }
        text = line; sub(/^[ \t]*[-*+][ \t]+/, "", text)
        print "<li>" inline(text) "</li>"
        next
      }
      close_list()
      para = para == "" ? line : para " " line
    }
    END { flush_paragraph(); close_list() }
  '
}

# Commit subjects since the previous release tag, as Markdown bullets.
notes_from_git() {
  local previous range
  previous="$(git -C "$ROOT_DIR" describe --tags --abbrev=0 --exclude "v${VERSION}" HEAD 2>/dev/null || true)"
  range="${previous:+${previous}..}HEAD"
  git -C "$ROOT_DIR" log --no-merges --max-count=40 --pretty=%s "$range" 2>/dev/null \
    | grep -viE '^(chore\(release\)|release|bump version|merge )' \
    | sed -E 's/^[a-zA-Z]+(\([^)]*\))?!?:[[:space:]]*//' \
    | awk 'NF { print "- " toupper(substr($0, 1, 1)) substr($0, 2) }' \
    || true
}

if [ -n "$NOTES_FILE" ]; then
  [ -f "$NOTES_FILE" ] || { echo "release-notes-html.sh: no such file: $NOTES_FILE" >&2; exit 1; }
  case "$NOTES_FILE" in
    *.html | *.htm) BODY="$(cat "$NOTES_FILE")" ;;
    *) BODY="$(markdown_to_html < "$NOTES_FILE")" ;;
  esac
else
  BULLETS="$(notes_from_git)"
  [ -n "$BULLETS" ] || BULLETS="- Bug fixes and improvements."
  BODY="$(printf "## What’s New\n\n%s\n" "$BULLETS" | markdown_to_html)"
fi

cat <<HTML
<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="color-scheme" content="light dark">
<style>
  :root { color-scheme: light dark; }
  html { background: #ffffff; }
  body {
    margin: 0;
    padding: 14px 18px 16px;
    font: 13px/1.45 -apple-system, BlinkMacSystemFont, system-ui, sans-serif;
    color: #1d1d1f;
    -webkit-font-smoothing: antialiased;
    -webkit-user-select: text;
  }
  h2 { margin: 0 0 8px; font-size: 14px; font-weight: 600; letter-spacing: -0.01em; }
  h3 { margin: 14px 0 6px; font-size: 12px; font-weight: 600; color: #6e6e73; }
  p { margin: 0 0 8px; }
  ul { margin: 0 0 10px; padding-left: 18px; }
  li { margin: 4px 0; }
  li::marker { color: #86868b; }
  strong { font-weight: 600; }
  code { font: 12px ui-monospace, "SF Mono", Menlo, monospace; padding: 1px 4px; border-radius: 4px; background: rgba(0, 0, 0, 0.06); }
  a { color: #0066cc; text-decoration: none; }
  a:hover { text-decoration: underline; }
  @media (prefers-color-scheme: dark) {
    html { background: #1e1e1e; }
    body { color: #f5f5f7; }
    h3 { color: #a1a1a6; }
    li::marker { color: #98989d; }
    code { background: rgba(255, 255, 255, 0.1); }
    a { color: #4aa3ff; }
  }
</style>
</head>
<body>
${BODY}
</body>
</html>
HTML
