# CLAUDE.md

## Telegram reply format
When a task arrives through the Telegram channel, always reply in this format:
✅ Status: Done / Failed / Need input
📝 Summary: 2-4 short lines on what was done
📂 Files changed (file names only, from `git status --porcelain`):
  M path/to/file
  A path/to/newfile
  D path/to/deletedfile
  (Write "No files changed" if `git status --porcelain` is empty.)
⚠️ Next step: one line on what the user should do next (or "None")

Rules:
- No full code or diffs unless explicitly asked.
- Never print secrets, bot tokens, or `.env` contents.
