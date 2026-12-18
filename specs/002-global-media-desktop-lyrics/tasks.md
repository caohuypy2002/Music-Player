# Tasks: Windows Global Media Hotkeys & Floating Desktop Karaoke Lyric Bar

- [x] T001 [US1] Implement `QAbstractNativeEventFilter`, Win32 `RegisterHotKey` / `WM_APPCOMMAND`, `180 ms` debounce, `simulateMediaCommand`, and desktop lyric properties/tray actions in `traycontroller.h` & `traycontroller.cpp`
- [x] T002 [US2] Create `DesktopLyricBar.qml` with 100 Hz word-synced karaoke highlight, drag handle, hover transport, and click-through pin lock
- [x] T003 [US2] Register `DesktopLyricBar.qml` in `CMakeLists.txt`, fix `MiniDockWindow.qml` branding, and wire toggles/shortcuts in `Main.qml`, `MoreMenu.qml`, `CommandPalette.qml`, `KeyboardFunction.qml`, `main.cpp`
- [x] T004 [US1] Add `TC-ENG-15 (Global Media Command Dispatch, Debounce & Desktop Lyric State)` in `musicloader.cpp`
- [x] T005 Verify `TC-ENG-15: PASS` and inspect `upgrade_p4_desktop_lyrics.png`
