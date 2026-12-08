#!/usr/bin/env python3
"""Render dark versions of the bundled exercise loops and posters with FFmpeg."""

from pathlib import Path
import subprocess
import tempfile


ROOT = Path(__file__).resolve().parents[2]
RESOURCES = ROOT / "Apps/iOS/BetterFitApp/Resources/ExerciseDemos"
PAPER_COLORS = {"ink": "0xF3F0E7", "toon": "0xEDEAE1"}
STAGE = "0x17171B"  # BFColors.surface in dark mode.


def render(source: Path, destination: Path, paper: str) -> None:
    # Key out the paper and tighten the matte to remove its bright edge.
    # Lift the equipment blacks so they read against the charcoal stage.
    filters = (
        f"[0:v]format=rgba,colorkey={paper}:0.065:0.12,"
        "colorlevels=romin=0.20:gomin=0.205:bomin=0.215:romax=0.91:gomax=0.91:bomax=0.93,"
        "split[graded][key];[key]alphaextract,erosion[mask];"
        "[graded][mask]alphamerge[figure];[1:v][figure]overlay=shortest=1"
    )
    options = (
        ["-an", "-c:v", "libx264", "-preset", "fast", "-crf", "22", "-threads", "2",
         "-pix_fmt", "yuv420p", "-movflags", "+faststart"]
        if source.suffix == ".mp4" else ["-frames:v", "1", "-q:v", "3", "-update", "1"]
    )
    subprocess.run(
        ["ffmpeg", "-hide_banner", "-loglevel", "error", "-filter_complex_threads", "2",
         "-i", str(source), "-f", "lavfi", "-i", f"color=c={STAGE}:s=960x540:r=30",
         "-filter_complex", filters, *options, str(destination)],
        check=True,
    )


def main() -> None:
    with tempfile.TemporaryDirectory() as workdir:
        outputs = []
        for style, paper in PAPER_COLORS.items():
            for source in sorted(RESOURCES.glob(f"{style}-*")):
                if source.suffix not in {".mp4", ".jpg"}:
                    continue
                output = Path(workdir) / f"dark-{source.name}"
                render(source, output, paper)
                outputs.append(output)
        for output in outputs:
            output.replace(RESOURCES / output.name)
    print(f"Rendered {len(outputs)} dark exercise assets")


if __name__ == "__main__":
    main()
