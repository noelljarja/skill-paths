#!/bin/sh
# Claude Code PostToolUse hook: formats any Elixir/HEEx file the agent just
# wrote or edited, so agent output always matches `mix format`.
# Reads the tool call JSON from stdin and extracts tool_input.file_path.

file=$(sed -n 's/.*"file_path"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n 1 | sed 's/\\\\/\//g')

case "$file" in
  *.ex | *.exs | *.heex)
    cd "$CLAUDE_PROJECT_DIR" || exit 0
    mix format "$file" >/dev/null 2>&1 || echo "format-elixir: mix format failed for $file" >&2
    ;;
esac

exit 0
