from __future__ import annotations

import os
import pathlib
import shutil

ROOT = pathlib.Path(__file__).resolve().parent.parent
HOME = pathlib.Path.home()


def dir_stats(p: pathlib.Path) -> tuple[int, int]:
    if not p.exists():
        return 0, 0
    if p.is_file():
        try:
            return p.stat().st_size, 1
        except OSError:
            return 0, 0
    total = 0
    files = 0
    for root, _, names in os.walk(p):
        for name in names:
            fp = os.path.join(root, name)
            try:
                total += os.path.getsize(fp)
                files += 1
            except OSError:
                pass
    return total, files


def fmt_size(b: int) -> str:
    if b >= 1024**3:
        return f"{b / (1024**3):.2f} GB"
    return f"{b / (1024**2):.1f} MB"


def main() -> None:
    total, used, free = shutil.disk_usage(ROOT)
    print(f"DISK_C: total={fmt_size(total)} | used={fmt_size(used)} | free={fmt_size(free)}")

    print("\n=== WORKSPACE (MusicPlayer) ===")
    ws_targets = [
        ("tools/stems (Demucs WAV cache)", ROOT / "tools" / "stems", "SAFE_AFTER_SYNC"),
        ("build/Desktop_Qt_6_6_3_MinGW_64_bit-Debug (old Qt build)", ROOT / "build" / "Desktop_Qt_6_6_3_MinGW_64_bit-Debug", "OLD_BUILD_UNUSED"),
        ("build/Desktop_Qt_6_9_3_llvm_mingw_64_bit-Debug (uninstalled Qt build)", ROOT / "build" / "Desktop_Qt_6_9_3_llvm_mingw_64_bit-Debug", "OLD_BUILD_UNUSED"),
        ("build/Desktop_Qt_6_10_0_llvm_mingw_64_bit-Debug (active build)", ROOT / "build" / "Desktop_Qt_6_10_0_llvm_mingw_64_bit-Debug", "KEEP_ACTIVE_APP"),
        (".venv_audio (optional Python AI + CUDA libs)", ROOT / ".venv_audio", "OPTIONAL_AI_TOOLS"),
        ("_backup_music_orig (backup MP3s/originals)", ROOT / "_backup_music_orig", "SAFE_IF_HAPPY_WITH_AUDIO"),
        ("tools/review_sources (covers, JSONs, audit dumps)", ROOT / "tools" / "review_sources", "SAFE_WORKING_FILES"),
        ("Music (36 mastered MP3s + ELRCs)", ROOT / "Music", "KEEP_LIBRARY"),
        ("test_run.log", ROOT / "test_run.log", "LOG_FILE"),
    ]
    for label, p, note in ws_targets:
        sz, cnt = dir_stats(p)
        print(f"  {fmt_size(sz):>10s} | {cnt:6d} files | {note:25s} | {label}")

    print("\n=== USER PROFILE CACHES & TEMP (Read-only check) ===")
    user_targets = [
        ("AppData/Local/Temp", HOME / "AppData" / "Local" / "Temp"),
        (".cache/huggingface (Whisper / HF models)", HOME / ".cache" / "huggingface"),
        (".cache/torch (Demucs / MMS_FA checkpoints)", HOME / ".cache" / "torch"),
        (".cache/pip", HOME / ".cache" / "pip"),
        ("AppData/Local/pip/cache", HOME / "AppData" / "Local" / "pip" / "cache"),
        ("AppData/Local/uv/cache", HOME / "AppData" / "Local" / "uv" / "cache"),
        ("AppData/Local/CrashDumps", HOME / "AppData" / "Local" / "CrashDumps"),
        ("AppData/Local/NVIDIA/DXCache", HOME / "AppData" / "Local" / "NVIDIA" / "DXCache"),
        ("AppData/Local/Microsoft/Windows/INetCache", HOME / "AppData" / "Local" / "Microsoft" / "Windows" / "INetCache"),
    ]
    for label, p in user_targets:
        sz, cnt = dir_stats(p)
        if sz > 0 or p.exists():
            print(f"  {fmt_size(sz):>10s} | {cnt:6d} files | {label}")

    dl = HOME / "Downloads"
    print("\n=== DOWNLOADS TOP ITEMS & AUDIO FILES ===")
    if dl.exists():
        dl_total, dl_cnt = dir_stats(dl)
        print(f"  Total Downloads: {fmt_size(dl_total)} ({dl_cnt} files)")
        ext_sizes: dict[str, int] = {}
        ext_counts: dict[str, int] = {}
        entries = []
        for entry in dl.iterdir():
            sz, cnt = dir_stats(entry)
            entries.append((sz, entry.is_dir(), cnt, entry.name))
        for entry in dl.rglob("*"):
            if entry.is_file():
                ext = entry.suffix.lower() or "(no ext)"
                try:
                    s = entry.stat().st_size
                except OSError:
                    s = 0
                ext_sizes[ext] = ext_sizes.get(ext, 0) + s
                ext_counts[ext] = ext_counts.get(ext, 0) + 1
        entries.sort(reverse=True)
        print("  Largest top-level items in Downloads:")
        for sz, is_dir, cnt, name in entries[:15]:
            kind = f"DIR({cnt})" if is_dir else "FILE"
            print(f"    {fmt_size(sz):>10s} | {kind:10s} | {name}")
        print("  By extension (top 10):")
        for ext, sz in sorted(ext_sizes.items(), key=lambda x: x[1], reverse=True)[:10]:
            print(f"    {fmt_size(sz):>10s} | {ext_counts[ext]:4d} files | {ext}")

    # Brain / Conversation artifacts in AppData
    brain_root = HOME / ".gemini" / "antigravity" / "brain"
    if brain_root.exists():
        sz, cnt = dir_stats(brain_root)
        print(f"\n=== ANTIGRAVITY ARTIFACTS CACHE ===\n  {fmt_size(sz):>10s} | {cnt:6d} files | {brain_root}")


if __name__ == "__main__":
    main()
