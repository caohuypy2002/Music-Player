"""PreToolUse safety guard for the MusicPlayer workspace on Windows.

Blocks destructive shell commands (recursive deletes, disk wipes, git clean/reset,
encoded PowerShell obfuscation, inline script deletions) and any file writes or
deletions targeting external drives (D:, E:, ...) or paths outside the workspace.
"""

from __future__ import annotations

import json
import os
import re
import sys
from pathlib import Path
from typing import Any

WORKSPACE_FALLBACK = Path(__file__).resolve().parents[2]

WRITE_TOOLS = frozenset({
    "write_file",
    "edit_file",
    "write_to_file",
    "replace_file_content",
    "multi_replace_file_content",
})

# Commands that always destroy files/history/disks or hide intent from inspection.
DESTRUCTIVE_COMMAND_PATTERNS: tuple[tuple[str, re.Pattern[str]], ...] = (
    (
        "CMD/PowerShell recursive or directory delete (rd/rmdir)",
        re.compile(
            r"(?:^|[;&|(\n`]|&&|\|\||cmd(?:\.exe)?\s+/[ck]\s*[\"']?)\s*(?:rd|rmdir)(?:\.exe)?\b"
            r"|\b(?:rd|rmdir)(?:\.exe)?\s+/[sq]\b",
            re.IGNORECASE,
        ),
    ),
    (
        "CMD file delete (del/erase)",
        re.compile(
            r"(?:^|[;&|(\n`]|&&|\|\||cmd(?:\.exe)?\s+/[ck]\s*[\"']?)\s*(?:del|erase)\b"
            r"|\b(?:del|erase)\s+/[sfqpa]\b",
            re.IGNORECASE,
        ),
    ),
    (
        "PowerShell delete cmdlet (Remove-Item / ri / Clear-RecycleBin / Clear-Content)",
        re.compile(
            r"\b(?:Remove-Item|Clear-RecycleBin|Clear-Content)\b"
            r"|(?:^|[;&|(\n`]|&&|\|\|)\s*ri\b",
            re.IGNORECASE,
        ),
    ),
    (
        "Unix/Git-Bash/WSL delete or raw disk write (rm/shred/sdelete/unlink/mkfs/wipefs/dd)",
        re.compile(
            r"(?:^|[;&|(\n/\\]|&&|\|\|)\s*(?:rm|shred|sdelete|unlink|mkfs(?:\.[a-z0-9]+)?|wipefs|dd)\b"
            r"|\brm\s+[^\n;|&]*(?:-[a-zA-Z]*[rf][a-zA-Z]*|--no-preserve-root)",
            re.IGNORECASE,
        ),
    ),
    (
        "Disk/partition format or wipe tool (format/diskpart/cipher /w/Format-Volume/Clear-Disk)",
        re.compile(
            r"(?:^|[;&|(\n])\s*format(?:\.com|\.exe)?(?:\s|$)"
            r"|\bformat(?:\.com|\.exe)?\s+[a-z]:"
            r"|\b(?:diskpart|cleanmgr|Format-Volume|Clear-Disk|Initialize-Disk|Remove-Partition|bcdedit|takeown|icacls)\b"
            r"|\brobocopy\b[^\n;|&]*(?:/mir|/purge)\b"
            r"|\bcipher\s+/w"
            r"|\bvssadmin\s+delete\b"
            r"|\breg\s+delete\b",
            re.IGNORECASE,
        ),
    ),
    (
        "Destructive git cleanup (git clean / reset --hard / force push)",
        re.compile(
            r"\bgit\s+clean\b"
            r"|\bgit\s+reset\s+--hard\b"
            r"|\bgit\s+checkout\s+--\s+\.(?:\s|$)"
            r"|\bgit\s+push\b[^\n;|&]*\s(?:--force|-f)\b",
            re.IGNORECASE,
        ),
    ),
    (
        "Inline Python/Node filesystem deletion API in shell command",
        re.compile(
            r"\bshutil\.rmtree\b|\bos\.(?:remove|unlink|rmdir)\b|\bPath\([^\n)]*\)\.unlink\b"
            r"|\bfs\.(?:rm|rmSync|rmdir|rmdirSync|unlink|unlinkSync)\b",
            re.IGNORECASE,
        ),
    ),
    (
        "Obfuscated or dynamically evaluated PowerShell (-EncodedCommand / Invoke-Expression)",
        re.compile(
            r"\b(?:powershell|pwsh)(?:\.exe)?\b[^\n;|&]*\s-(?:ec|enc|enco|encod|encode|encoded[a-z]*)\b"
            r"|\bInvoke-Expression\b"
            r"|(?:^|[;&|(\n])\s*iex\b"
            r"|\[Convert\]::FromBase64String",
            re.IGNORECASE,
        ),
    ),
)

# External drive letters (any drive letter except C:) or UNC network shares.
EXTERNAL_DRIVE_PATTERN = re.compile(
    r"(?<![A-Za-z0-9_])([abd-zABD-Z]):[\\/]"
    r"|(?:^|[\s\"'=,(])([abd-zABD-Z]):(?=$|[\s\"');,&|])"
)
UNC_PATH_PATTERN = re.compile(r"(?:^|[\s\"'=])\\\\[A-Za-z0-9._-]+\\")

PROTECTED_C_SYSTEM_DIRS = (
    Path("C:/Windows"),
    Path("C:/Program Files"),
    Path("C:/Program Files (x86)"),
    Path("C:/ProgramData"),
)


def _normalize_path(raw_path: str) -> Path:
    expanded = os.path.expandvars(os.path.expanduser(raw_path.strip()))
    return Path(os.path.abspath(expanded))


def _is_within(child: Path, parent: Path) -> bool:
    try:
        child_norm = os.path.normcase(str(child.resolve(strict=False)))
        parent_norm = os.path.normcase(str(parent.resolve(strict=False)))
        return child_norm == parent_norm or child_norm.startswith(parent_norm.rstrip("\\/") + os.sep)
    except OSError:
        return False


def _allowed_roots(payload: dict[str, Any]) -> tuple[list[Path], list[Path]]:
    workspace_roots = [
        _normalize_path(p)
        for p in (payload.get("workspacePaths") or [])
        if isinstance(p, str) and p.strip()
    ]
    if not workspace_roots:
        workspace_roots = [WORKSPACE_FALLBACK]

    extra_roots: list[Path] = []
    artifact_dir = payload.get("artifactDirectoryPath")
    if isinstance(artifact_dir, str) and artifact_dir.strip():
        extra_roots.append(_normalize_path(artifact_dir))
    return workspace_roots, extra_roots


def _check_command(command_line: str) -> dict[str, str]:
    drive_match = EXTERNAL_DRIVE_PATTERN.search(command_line)
    if drive_match:
        letter = (drive_match.group(1) or drive_match.group(2) or "?").upper()
        return {
            "decision": "deny",
            "reason": (
                f"Blocked by safety guard: command references non-workspace drive '{letter}:'. "
                "Operations are restricted to the MusicPlayer project on C:."
            ),
        }

    if UNC_PATH_PATTERN.search(command_line):
        return {
            "decision": "deny",
            "reason": "Blocked by safety guard: UNC network share paths (\\\\server\\share) are forbidden.",
        }

    # Guard against bare C:\ root arguments (e.g. targeting C:\ directly).
    if re.search(r"(?:^|[\s\"'=])C:[\\/](?=[\s\"']|$)", command_line, re.IGNORECASE):
        return {
            "decision": "deny",
            "reason": "Blocked by safety guard: command targets drive root 'C:\\'.",
        }

    for label, pattern in DESTRUCTIVE_COMMAND_PATTERNS:
        if pattern.search(command_line):
            return {
                "decision": "deny",
                "reason": (
                    f"Blocked by safety guard ({label}). "
                    "Use non-destructive moves to a workspace backup folder instead of shell deletes."
                ),
            }

    return {"decision": "allow"}


def _extract_target_path(args: dict[str, Any]) -> str | None:
    for key in ("Path", "path", "filePath", "file_path", "AbsolutePath", "TargetFile"):
        val = args.get(key)
        if isinstance(val, str) and val.strip():
            return val.strip()
    return None


def _check_write_tool(args: dict[str, Any], payload: dict[str, Any]) -> dict[str, str]:
    raw_path = _extract_target_path(args)
    if not raw_path:
        return {"decision": "allow"}

    if raw_path.startswith("\\\\") or EXTERNAL_DRIVE_PATTERN.search(raw_path):
        return {
            "decision": "deny",
            "reason": f"Blocked by safety guard: cannot modify path on external drive or UNC share ({raw_path}).",
        }

    target = _normalize_path(raw_path)
    for sys_dir in PROTECTED_C_SYSTEM_DIRS:
        if _is_within(target, sys_dir):
            return {
                "decision": "deny",
                "reason": f"Blocked by safety guard: cannot write inside Windows system directory ({sys_dir}).",
            }

    workspace_roots, extra_roots = _allowed_roots(payload)

    # Protect the guard itself against silent modification without user confirmation.
    for root in workspace_roots:
        guard_dir = root / ".agents"
        if _is_within(target, guard_dir):
            return {
                "decision": "force_ask",
                "reason": f"Modifying workspace safety configuration ({target.name}) requires explicit user confirmation.",
            }

    if any(_is_within(target, root) for root in workspace_roots + extra_roots):
        return {"decision": "allow"}

    return {
        "decision": "force_ask",
        "reason": f"Write target is outside the MusicPlayer workspace ({target}).",
    }


def evaluate_payload(payload: dict[str, Any]) -> dict[str, str]:
    """Evaluate a PreToolUse hook JSON payload and return an Antigravity decision dict."""
    tool_call = payload.get("toolCall")
    if not isinstance(tool_call, dict):
        return {"decision": "force_ask", "reason": "Malformed PreToolUse payload: missing toolCall."}

    tool_name = str(tool_call.get("name") or "").lower()
    raw_args = tool_call.get("args") or {}
    if isinstance(raw_args, str):
        try:
            raw_args = json.loads(raw_args)
        except json.JSONDecodeError:
            raw_args = {}
    if not isinstance(raw_args, dict):
        raw_args = {}

    if tool_name == "run_command":
        cmd = str(raw_args.get("CommandLine") or raw_args.get("command") or "")
        return _check_command(cmd)

    if tool_name in WRITE_TOOLS:
        return _check_write_tool(raw_args, payload)

    return {"decision": "allow"}


def main() -> int:
    try:
        raw = sys.stdin.buffer.read().decode("utf-8-sig", errors="replace").strip()
        if not raw:
            json.dump({"decision": "allow"}, sys.stdout)
            return 0
        payload = json.loads(raw)
        result = evaluate_payload(payload)
    except Exception as exc:  # Fail closed by forcing explicit user approval on unexpected parser errors.
        result = {
            "decision": "force_ask",
            "reason": f"Safety guard encountered an unexpected error: {exc}",
        }

    json.dump(result, sys.stdout)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
