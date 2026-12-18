<!--
Sync Impact Report:
- Version change: template (unversioned) -> 1.0.0
- Modified principles:
  - [PRINCIPLE_1_NAME] -> I. Bit-Clean Signal Integrity & Deterministic DSP
  - [PRINCIPLE_2_NAME] -> II. Strict Windows Safety & Non-Destructive Operations (NON-NEGOTIABLE)
  - [PRINCIPLE_3_NAME] -> III. Automated Verification Before Completion (NON-NEGOTIABLE)
  - [PRINCIPLE_4_NAME] -> IV. Synchronized Media Library & MIR Fidelity
  - [PRINCIPLE_5_NAME] -> V. Layered Cockpit UX & Backward Compatibility
- Added sections:
  - Technology Stack & Platform Constraints
  - Development Workflow & Quality Gates
- Removed sections: None
- Follow-up TODOs: None (all placeholders resolved from active repository architecture)
-->

# AURALIS (MusicPlayer) Constitution

## Core Principles

### I. Bit-Clean Signal Integrity & Deterministic DSP

All real-time audio processing in `AudioDspEngine` MUST execute on the isolated,
time-critical `DspAudioWorker` thread and MUST never block the QML GUI thread.
When all coloring effects (EQ, RIAA, Tube, Vocal Cut, Ambient, `-14 LUFS` AGC,
and active Smart AutoMix crossover) are inactive, the audio pipeline MUST remain
in bit-exact unity pass-through with zero unintended gain or spectral coloring.
Smart AutoMix DJ Bass-Swap filtering MUST activate only during live transitions
and MUST reset cleanly to `20 Hz` bypass on transition end, cancellation, or
manual track skip. All nonlinear stages MUST remain NaN/Inf-free and protected
by the C1-continuous soft limiter.

### II. Strict Windows Safety & Non-Destructive Operations (NON-NEGOTIABLE)

Every human contributor and AI agent operating in this repository MUST obey the
rules declared in `AGENTS.md`. Recursive or permanent shell deletion commands
(`rm`, `del`, `rd`, `rmdir`, `Remove-Item`, `ri`, `unlink`, `git clean`,
`git reset --hard`, or wrapped equivalents) are strictly forbidden. File writes
MUST stay strictly inside the `MusicPlayer` repository workspace (and active
agent artifact directory). Importing external audio or reference files MUST use
read-only copy operations without modifying or deleting external user folders
(`Downloads`, `Desktop`, `Documents`, `Pictures`) or non-`C:` drives. Existing
safety guard hooks under `.agents/hooks.json` and `.agents/scripts/` MUST NOT be
modified without explicit user confirmation.

### III. Automated Verification Before Completion (NON-NEGOTIABLE)

No C++, DSP, QML, or media-pipeline change may be declared complete without
passing deterministic post-edit verification. C++ and QML edits MUST build cleanly
via `cmake --build` (`Qt 6.10.0 llvm-mingw_64`, `0` errors) and pass 100% of both
automated diagnostic suites (`--run-dsp-tests` covering `TC-ENG-*` & `TC-DSP-*`,
and `--run-analog-tests` covering `TC-PHYS-*`, `TC-AUDIO-*`, `TC-PERF-*`, and
`TC-PCM-*`). Any new DSP stage or playback engine capability MUST include a
corresponding automated diagnostic test case (`TC-DSP-*` or `TC-ENG-*`). Visible
UI changes MUST be verified via `--screenshot` captures inspected directly with
zero QML runtime warnings in `test_run.log`.

### IV. Synchronized Media Library & MIR Fidelity

Every audio track added to `Music/` MUST pass `tools/verify_mastered_library.py`
and be indexed in `Music/automix_metadata.json` via
`tools/analyze_automix_metadata.py`. Mastered tracks MUST carry clean ID3v2.3
metadata (`TIT2`, `TPE1`, `TALB`, `TDRC`, `TCON`, `TCOM`), peak-safe EBU R128
ReplayGain tags (`-14.0 LUFS` target), HD cover art (`600..1024 px`), and
word-level enhanced `.lrc` lyrics synchronized to isolated Demucs vocal stems
(`USLT` identical to the companion `.lrc` file). Lyrics normalization MUST
preserve full Unicode fidelity (including Vietnamese `đ`/`Đ` alignment support).

### V. Layered Cockpit UX & Backward Compatibility

Business logic, audio decoding, MIR metadata lookup, and DSP filtering MUST live
in C++ (`MusicLoader`, `AudioDspEngine`, `WaveformWorker`, `TrayController`),
while QML (`Main.qml` and panel components) MUST remain declarative presentation
and interaction layers. Existing `Q_PROPERTY` and `Q_INVOKABLE` contracts (such
as `crossfadeSeconds`, `applyVibeScene`, and `signalPathNodes`) MUST remain
backward-compatible when extending features. UI layouts MUST preserve dark
obsidian frosted-glass studio aesthetics, readable contrast across dynamic album
themes, and zero overlapping or clipped controls at supported cockpit sizes.

## Technology Stack & Platform Constraints

- **Application Core:** C++17, Qt 6.10.0 (`Core`, `Quick`, `Multimedia`,
  `QuickControls2`, `Widgets`, `ShaderTools`, `Svg`), built with CMake + Ninja using
  `C:\Qt\6.10.0\llvm-mingw_64` and `C:\Qt\Tools\llvm-mingw1706_64`.
- **Target Executable:** `appASSIGMENT_MusicPlayer.exe` under
  `build/Desktop_Qt_6_10_0_llvm_mingw_64_bit-Debug/`.
- **Optional Audio & MIR Tooling:** Optional local Python virtual environment `.venv_audio`
  (`torch`, `torchaudio`, `demucs`, `faster-whisper`, `soundfile`, `mutagen`,
  `numpy`, `Pillow`) and bundled static FFmpeg/FFprobe binaries. The core app and
  automated test suites MUST pass even when `.venv_audio` is not installed.
- **Windows Path & Shell Hygiene:** Scripts MUST pass path arguments via array
  APIs (`subprocess.run([...])`) or clean PowerShell quoting—never `cmd /c`
  concatenation with raw `\"` escaping.

## Development Workflow & Quality Gates

- **Spec-Driven Development (SDD):** New features SHOULD progress through
  `/speckit-specify` → `/speckit-clarify` (when ambiguous) → `/speckit-plan` →
  `/speckit-tasks` → `/speckit-implement` → `/speckit-converge`, storing
  artifacts under `specs/<feature>/`.
- **Bug Triage & Idea Assessment:** Defect investigations SHOULD use the
  installed `bug` extension (`/speckit-bug-assess` → `/speckit-bug-fix` →
  `/speckit-bug-test` under `.specify/bugs/<slug>/`). Exploratory concepts
  SHOULD use the `assess` extension (`/speckit-assess-intake` through
  `/speckit-assess-decide` under `.specify/assessments/<slug>/`).
- **Definition of Done:** Every completed task MUST leave all existing and new
  automated C++ tests passing, `tools/verify_mastered_library.py` passing when
  `Music/` changes, and zero untracked temporary debris inside `Music/`.

## Governance

This Constitution supersedes ad-hoc development habits and guides all Spec Kit
planning, task breakdown, implementation, and convergence reviews. Runtime
workspace safety rules in `AGENTS.md` remain binding at all times and cannot be
relaxed by feature specs.

Amendments to this Constitution MUST be made through `/speckit-constitution`
with an explicit semantic version bump:

- **MAJOR:** Backward-incompatible removal or redefinition of a Core Principle.
- **MINOR:** Addition of a new principle/section or material governance expansion.
- **PATCH:** Clarifications, wording improvements, or non-semantic refinements.

Every `/speckit-plan`, `/speckit-analyze`, and `/speckit-converge` check MUST
verify compliance against Core Principles I–V and explicitly document any
justified technical trade-off before implementation proceeds.

**Version**: 1.0.0 | **Ratified**: 2026-11-23 | **Last Amended**: 2026-11-23
