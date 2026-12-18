"""Shared helper utilities for MusicPlayer media auditing, loudness, and metadata."""

from __future__ import annotations

import os
import pathlib
import shutil


def build_tool_env() -> tuple[dict[str, str], dict[str, str]]:
    """Locate uv, ffmpeg, ffprobe, and fpcalc across PATH and WinGet Packages."""
    env = os.environ.copy()
    winget_root = pathlib.Path(os.path.expandvars(r"%LOCALAPPDATA%\Microsoft\WinGet"))
    extra_dirs: list[str] = []

    links_dir = winget_root / "Links"
    if links_dir.is_dir():
        extra_dirs.append(str(links_dir))

    packages_dir = winget_root / "Packages"
    found: dict[str, str] = {}
    targets = ("uv.exe", "fpcalc.exe", "ffmpeg.exe", "ffprobe.exe")

    if packages_dir.is_dir():
        for exe_name in targets:
            for match in packages_dir.rglob(exe_name):
                if match.is_file():
                    stem = exe_name[:-4]
                    found[stem] = str(match)
                    parent = str(match.parent)
                    if parent not in extra_dirs:
                        extra_dirs.append(parent)
                    break

    if extra_dirs:
        env["PATH"] = os.pathsep.join(extra_dirs) + os.pathsep + env.get("PATH", "")

    for exe_name in targets:
        stem = exe_name[:-4]
        if stem not in found:
            resolved = shutil.which(exe_name, path=env["PATH"])
            if resolved:
                found[stem] = resolved

    return found, env
