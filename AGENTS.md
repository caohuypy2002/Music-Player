# Workspace Safety & Data-Protection Rules (MusicPlayer)

These rules apply automatically to **every session and subagent** operating in this repository.

## 1. Zero Destructive Deletions (Hard Ban)
- **NEVER** run recursive or permanent shell deletion commands: `rd`, `rmdir`, `del`, `erase`, `Remove-Item`, `ri`, `rm`, `shred`, `sdelete`, `unlink`, `format`, `diskpart`, `robocopy /MIR`, `robocopy /PURGE`, `git clean`, or `git reset --hard`.
- **NEVER** wrap destructive commands inside `cmd /c "..."` or encoded PowerShell (`-EncodedCommand`, `Invoke-Expression`, `iex`), or inline `shutil.rmtree` / `os.remove` one-liners.
- When retiring or replacing project files (e.g., replacing audio tracks in `Music/`), **back them up or move them** to a timestamped quarantine/backup directory inside the workspace (or send them to the Windows Recycle Bin with explicit approval), never permanently delete them via shell.

## 2. Strict Workspace Boundary (No External Drives / System Paths)
- **NEVER** read, write, move, or delete files on non-`C:` drives (`D:\`, `E:\`, etc.), UNC network shares (`\\server\share`), Windows system directories (`C:\Windows`, `C:\Program Files`, `C:\ProgramData`), or the root `C:\` directory.
- Restrict all writes to this repository workspace (`MusicPlayer`) and the current conversation's artifact directory.
- Do not modify `.agents/` safety configuration files without explicit user confirmation.

## 3. Windows Path Quoting Hygiene
- Avoid `cmd /c` string concatenation with backslashes and quotes (`\"`), which truncates paths under `cmd.exe`. Pass argument arrays cleanly via Python `subprocess.run([...])` or PowerShell without raw `\"` escaping.
