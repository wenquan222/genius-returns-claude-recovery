# Claude Desktop Session Recovery for Windows

A non-official recovery utility that re-registers existing local Claude Code transcripts in the current account's Claude Desktop **Code → Recents** sidebar.

It is intended for cases where:

- an old Claude account is inaccessible or disabled;
- you signed into a new Pro/Max/Team account;
- project files and `%USERPROFILE%\.claude\projects\...\*.jsonl` still exist;
- `claude --resume <session-id>` works in the CLI;
- Claude Desktop shows no sessions.

The tool does **not** bypass account restrictions, restore cloud Chat/Cowork history, upload data, or modify transcript JSONL files. It only rebuilds small Desktop index entries that point to transcripts already present on your computer.

## How it works

```text
~/.claude/projects/<project>/<session-id>.jsonl
                      │
                      │ cliSessionId
                      ▼
Claude/claude-code-sessions/<account>/<profile>/local_<id>.json
```

Claude Code CLI transcripts are local and project-scoped. Claude Desktop maintains a separate per-account sidebar index. After an account change or index loss, the transcript may remain intact while the Desktop entry is missing.

## Quick start

1. Back up `%USERPROFILE%\.claude` and your project directories.
2. Sign in to the destination account in Claude Desktop.
3. Create one temporary local Code session, send a message, and wait for a reply.
4. Fully quit Claude Desktop from the system tray.
5. Run `运行预览.cmd` to inspect what will be restored.
6. Run `运行恢复.cmd`, select the temporary session as the template, and type `RESTORE`.
7. Reopen Claude Desktop, choose **Code → Show all sessions**, and group by Project.

Run with **Windows PowerShell 5.1** (`powershell.exe`):

```powershell
.\restore-claude-desktop-sessions.ps1
.\restore-claude-desktop-sessions.ps1 -Apply
```

Filter by project:

```powershell
.\restore-claude-desktop-sessions.ps1 `
  -ProjectPathLike "*my-project*", "D:\work\*" `
  -Apply
```

## Safety

- Preview mode is the default.
- Apply mode requires Desktop to be closed and explicit confirmation.
- The destination profile index is backed up automatically.
- Main UUID transcripts are scanned; subagent workflow logs are excluded.
- Original JSONL files and source repositories are never modified.
- No network access is used.
- Reruns are idempotent because index names are deterministic.

## Important limitation

The Claude Desktop local index is not a documented stable API. The tool clones the schema of a Desktop-created template from the current app version and overwrites only the session identity, path, title, and timestamp fields. Future app versions may change the schema.

See the Chinese [README](README.md) for the full walkthrough, troubleshooting, MSIX paths, and references.

## License

MIT. This project is not affiliated with Anthropic.
