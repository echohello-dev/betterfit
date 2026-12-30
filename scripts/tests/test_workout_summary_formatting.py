"""Exercise the actual Swift display helpers without loading SwiftUI or a simulator."""

from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[2]


def declaration(source: str, signature: str) -> str:
    start = source.index(signature)
    opening = source.index("{", start)
    depth = 1
    end = opening + 1
    while depth:
        if source[end] == "{":
            depth += 1
        elif source[end] == "}":
            depth -= 1
        end += 1
    return source[start:end].replace("private ", "", 1)


@unittest.skipUnless(shutil.which("swift"), "Swift is required to execute display helpers")
class WorkoutSummaryFormattingTests(unittest.TestCase):
    def test_summary_matches_log_for_recorded_volume_and_duration(self):
        app = ROOT / "Apps/iOS/BetterFitApp"
        summary = (app / "Features/ActiveWorkout/WorkoutSummaryView.swift").read_text()
        log = (app / "Features/Log/WorkoutLogFormatting.swift").read_text()
        source = "\n".join([
            (app / "DesignSystem/BFFormat.swift").read_text(),
            (ROOT / "Sources/BetterFit/WeightUnitSetting.swift").read_text(),
            (ROOT / "Sources/BetterFit/Models/WorkoutDurationFormatting.swift").read_text(),
            "enum WorkoutLogFormatting {",
            declaration(log, "    static func compactVolume("),
            "}",
            "struct SummaryData { let duration: TimeInterval }",
            "struct SummaryHarness { let data: SummaryData; let weightUnit: WeightUnitSetting",
            declaration(summary, "    private var durationLabel: String {"),
            declaration(summary, "    private func volumeShort("),
            "}",
            r'''
var checks = 0
let durations: [(Double, String)] = [
    (0, "—"), (-1, "—"), (.nan, "—"), (.infinity, "—"), (1e22, "—"),
    (0.1, "< 1 min"), (29.999, "< 1 min"), (30, "1 min"), (59.999, "1 min"),
    (60, "1 min"), (89.999, "1 min"), (90, "2 min"), (3599, "1h"),
    (3600, "1h"), (3630, "1h 1m")
]
for (seconds, expected) in durations {
    let summary = SummaryHarness(data: SummaryData(duration: seconds), weightUnit: .kg)
    precondition(summary.durationLabel == expected, "Unexpected summary duration for \(seconds)")
    precondition(summary.durationLabel == (WorkoutDurationFormatting.sessionDuration(seconds) ?? "—"))
    checks += 1
}
for unit in WeightUnitSetting.allCases {
    let summary = SummaryHarness(data: SummaryData(duration: 60), weightUnit: unit)
    precondition(summary.volumeShort(22.5 * 13) == (unit == .kg ? "293" : "645"))
    checks += 1
    for volume in [0, -1, .nan, .infinity, 292.49, 292.5, 999.5, 1000, 1_000_000] {
        precondition(summary.volumeShort(volume) ==
            (WorkoutLogFormatting.compactVolume(kilograms: volume, unit: unit) ?? "—"))
        checks += 1
    }
}
print("PASS: \(checks) summary/log display checks")
''',
        ])
        with tempfile.TemporaryDirectory(prefix="betterfit-summary-") as directory:
            harness = Path(directory) / "SummaryFormatting.swift"
            harness.write_text(source)
            result = subprocess.run(
                ["swift", str(harness)], capture_output=True, text=True, timeout=60, check=False
            )
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("PASS: 35 summary/log display checks", result.stdout)


if __name__ == "__main__":
    unittest.main()
