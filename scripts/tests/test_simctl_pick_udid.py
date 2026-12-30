import unittest

from scripts.simctl_pick_udid import devices_for_runtime


class SimulatorSelectionTests(unittest.TestCase):
    def test_latest_uses_numeric_versions_and_accepts_renamed_phones(self):
        phone = {"name": "BetterFit", "deviceTypeIdentifier": "com.apple.CoreSimulator.SimDeviceType.iPhone-17"}
        runtimes = {
            "com.apple.CoreSimulator.SimRuntime.iOS-26-9": [{"name": "iPhone 16"}],
            "com.apple.CoreSimulator.SimRuntime.iOS-26-10": [phone],
            "com.apple.CoreSimulator.SimRuntime.iOS-27-0": [{"name": "iPad"}, {"name": "iPhone", "isAvailable": False}],
        }
        self.assertEqual(devices_for_runtime(runtimes, "latest-ios"), [phone])

    def test_no_iphone_and_explicit_runtime(self):
        watches = [{"name": "Apple Watch"}]
        runtimes = {"watchOS": watches}
        self.assertEqual(devices_for_runtime(runtimes, "latest-ios"), [])
        self.assertEqual(devices_for_runtime(runtimes, "watchOS"), watches)

    def test_destination_retries_timeout_once(self):
        import os
        import subprocess
        import tempfile
        from pathlib import Path

        with tempfile.TemporaryDirectory() as directory:
            python = Path(directory) / "python3"
            python.write_text('#!/bin/bash\ncase "$*" in *"seconds 15") exit 2;; *"seconds 60") echo phone;; *) exit 1;; esac\n')
            python.chmod(0o755)
            result = subprocess.run(
                ["bash", "scripts/ui_test_destination.sh"],
                env={**os.environ, "PATH": directory + ":" + os.environ["PATH"], "IOS_SIMULATOR_UDID": ""},
                check=True, capture_output=True, text=True,
            )
            self.assertEqual(result.stdout.strip(), "phone")
