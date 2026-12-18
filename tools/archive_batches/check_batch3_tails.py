from __future__ import annotations

import pathlib
import numpy as np
import soundfile as sf

ROOT = pathlib.Path(__file__).resolve().parent.parent
STEM_DIR = ROOT / "tools" / "stems" / "vocals16k"


def inspect_slice(stem: str, start_s: float, end_s: float, step_s: float = 1.0) -> None:
    wav, sr = sf.read(str(STEM_DIR / f"{stem}.wav"), dtype="float32")
    if wav.ndim > 1:
        wav = np.mean(wav, axis=1)
    print(f"\n=== {stem} [{start_s:.1f}s -> {end_s:.1f}s] ===")
    t = start_s
    while t < end_s:
        i0 = int(round(t * sr))
        i1 = min(len(wav), int(round((t + step_s) * sr)))
        if i1 <= i0:
            break
        seg = wav[i0:i1]
        rms = float(np.sqrt(np.mean(seg * seg) + 1e-12))
        bar = "#" * min(30, int(rms * 140))
        mm = int(t // 60)
        ss = t - mm * 60
        print(f"  {mm:02d}:{ss:05.2f} ({t:6.2f}s) rms={rms:.4f} {bar}")
        t += step_s


def main() -> None:
    inspect_slice("Hyouri Ittai", 12.0, 42.0, 1.0)
    inspect_slice("Hyouri Ittai", 118.0, 140.0, 1.0)
    inspect_slice("Hyouri Ittai", 306.0, 344.0, 1.0)
    inspect_slice("Father to Son", 107.0, 138.0, 1.0)
    inspect_slice("Out of Touch", 232.0, 249.0, 1.0)
    inspect_slice("Bohemian Rhapsody", 328.0, 355.0, 1.0)
    inspect_slice("Don't Stop Me Now", 184.0, 214.0, 1.0)


if __name__ == "__main__":
    main()
