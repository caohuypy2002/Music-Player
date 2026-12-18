# Implementation Plan: Windows Global Media Hotkeys & Floating Desktop Karaoke Lyric Bar

**Branch**: `002-global-media-desktop-lyrics` | **Spec**: [spec.md](./spec.md)

## Technical Context
- **Compiler Toolchain**: `C:/Qt/Tools/llvm-mingw1706_64/bin/clang++.exe` + Qt 6.9.3 (`Widgets`, `Quick`, `Gui`, `QAbstractNativeEventFilter`), standard Win32 `user32` `RegisterHotKey`/`UnregisterHotKey` + `WM_APPCOMMAND` (no missing WinRT SDK dependency).

## Constitution Check
- **Principle II (Windows Safety)**: Guards `RegisterHotKey` off during diagnostic CLI modes; unregisters cleanly in `~TrayController()`. **PASS.**
- **Principle III (Verification)**: Diagnostic `TC-ENG-15` validates dispatch & `180 ms` debounce + screenshot `--desktop-lyrics` verifies QML rendering. **PASS.**
- **Principle V (Layered UX)**: Win32 native event capture stays in `TrayController` C++; `DesktopLyricBar.qml` handles glass layout & 100 Hz word highlighting via `precisePositionMs`. **PASS.**

## Architecture Decisions
1. **Win32 `RegisterHotKey` + `WM_APPCOMMAND` over WinRT C++/WinRT**: Already available natively in `<windows.h>` + `user32` (guaranteed zero missing header build issues under `llvm-mingw`), with hardware keys (`VK_MEDIA_PLAY_PAUSE`, `NEXT`, `PREV`, `STOP`) working globally even when minimized to tray.
2. **Word-Level Render Reuse**: Reuse `musicLoader.parsedLyrics` word list (`text`, `startMs`, `endMs`) at `100 Hz` without extra regex parsing in QML.
