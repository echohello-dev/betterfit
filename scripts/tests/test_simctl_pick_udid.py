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
