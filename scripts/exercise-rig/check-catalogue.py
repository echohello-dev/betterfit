#!/usr/bin/env python3
"""Compile the actual native demo lookup and check all shipped catalogue assets."""
import pathlib
import subprocess
import tempfile

ROOT = pathlib.Path(__file__).resolve().parents[2]
HERE = pathlib.Path(__file__).resolve().parent
resources = ROOT / "Apps/iOS/BetterFitApp/Resources/ExerciseDemos"
with tempfile.TemporaryDirectory(prefix="catalogue-check-") as work:
    work = pathlib.Path(work)
    (work / "main.swift").write_text((HERE / "catalogue-checks.swift").read_text())
    binary = work / "check"
    subprocess.run(["swiftc", "-O", str(work / "main.swift"),
                    str(ROOT / "Sources/BetterFit/Models/Exercise.swift"),
                    str(ROOT / "Sources/BetterFit/Models/ExerciseTemplate.swift"),
                    str(ROOT / "Apps/iOS/BetterFitApp/Components/ExerciseRig/ExerciseDemoCatalog.swift"),
                    "-o", str(binary)], check=True)
    subprocess.run([str(binary), str(resources / "exercise-demos.json"), str(resources)], check=True)
