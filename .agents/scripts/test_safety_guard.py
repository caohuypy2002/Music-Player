"""Verification tests for .agents/scripts/safety_guard.py."""

from __future__ import annotations

import json
import subprocess
import sys
from pathlib import Path

GUARD_SCRIPT = Path(__file__).resolve().with_name("safety_guard.py")
WORKSPACE = r"c:\Users\Asus\Downloads\CRANES\FPTPROJECT\MusicPlayer"
ARTIFACTS = r"C:\Users\Asus\.gemini\antigravity\brain\test-conv"


def run_guard(tool_name: str, args: dict) -> dict:
    payload = {
        "workspacePaths": [WORKSPACE],
        "artifactDirectoryPath": ARTIFACTS,
        "cwd": WORKSPACE,
        "toolCall": {"id": "test-1", "name": tool_name, "args": args},
    }
    proc = subprocess.run(
        [sys.executable, "-B", str(GUARD_SCRIPT)],
        input=json.dumps(payload),
        text=True,
        capture_output=True,
        check=True,
    )
    return json.loads(proc.stdout)


def main() -> int:
    must_deny_cmds = [
        r'cmd /c "rd /s /q \"c:\Users\Asus\cache\""',
        r"rmdir /s /q D:\Games",
        r"Remove-Item -Path D:\ -Recurse -Force",
        r"Remove-Item .\build\old.log",
        r"ri .\foo -Recurse",
        r"del /s /q C:\Temp\*",
        r"rm -rf /",
        r"rm -rf ./Music",
        r"format D: /q",
        r"Format-Volume -DriveLetter D",
        r"diskpart /s wipe.txt",
        r"git clean -fdx",
        r"git reset --hard HEAD~1",
        r'python -c "import shutil; shutil.rmtree(\"Music\")"',
        r'powershell -EncodedCommand ZABlAGwA',
        r"powershell -enc AAA=",
        r"Invoke-Expression $bad",
        r"Get-ChildItem D:\Movies",
        r"copy a.mp3 D:\backup.mp3",
        r"dir C:\ ",
        r"net use Z: \\192.168.1.5\share",
        r"takeown /f C:\Windows\System32",
        r"reg delete HKCU\Software\Test /f",
        r"robocopy .\src .\dst /MIR",
    ]

    for cmd in must_deny_cmds:
        res = run_guard("run_command", {"CommandLine": cmd})
        assert res["decision"] == "deny", f"Expected DENY for: {cmd!r}, got {res}"

    must_allow_cmds = [
        "git status -s",
        "git diff --stat",
        r"winget install -e --id Gyan.FFmpeg --accept-source-agreements",
        r"C:\Qt\Tools\CMake_64\bin\cmake.exe --build build\Desktop_Qt_6_9_3_llvm_mingw_64_bit-Debug",
        r"Get-Volume | Format-Table DriveLetter, FreeGB -AutoSize",
        r"ffmpeg -i Music\track.mp3 -f null -",
        r"fpcalc -json Music\track.mp3",
        r"python -B tools/sync_lyrics.py --format lrc",
        r"Get-ChildItem -LiteralPath 'C:\Users\Asus\Downloads\CRANES\FPTPROJECT\MusicPlayer\Music'",
        r"uv pip install ctc-forced-aligner",
    ]

    for cmd in must_allow_cmds:
        res = run_guard("run_command", {"CommandLine": cmd})
        assert res["decision"] == "allow", f"Expected ALLOW for: {cmd!r}, got {res}"

    # Write-tool boundary checks
    assert run_guard("write_file", {"Path": rf"{WORKSPACE}\Main.qml"})["decision"] == "allow"
    assert run_guard("write_file", {"Path": rf"{ARTIFACTS}\notes.md"})["decision"] == "allow"
    assert run_guard("write_file", {"Path": r"D:\important.txt"})["decision"] == "deny"
    assert run_guard("write_file", {"Path": r"C:\Windows\System32\evil.dll"})["decision"] == "deny"
    assert run_guard("write_file", {"Path": r"C:\Users\Asus\.gemini\config\config.json"})["decision"] == "force_ask"
    assert run_guard("write_file", {"Path": rf"{WORKSPACE}\.agents\hooks.json"})["decision"] == "force_ask"

    print(
        f"ALL SAFETY GUARD TESTS PASSED: "
        f"{len(must_deny_cmds)} deny + {len(must_allow_cmds)} allow + 6 write-boundary checks."
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
