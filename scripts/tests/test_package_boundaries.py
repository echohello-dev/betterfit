import copy
import importlib.util
from pathlib import Path
import tempfile
import unittest


SPEC = importlib.util.spec_from_file_location(
    "check_package_boundaries", Path(__file__).resolve().parents[1] / "check_package_boundaries.py"
)
boundary = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(boundary)


class PackageBoundaryTests(unittest.TestCase):
    def setUp(self):
        self.directory = tempfile.TemporaryDirectory()
        self.addCleanup(self.directory.cleanup)
        self.root = Path(self.directory.name)
        self.project = {"targets": {
            name: {"type": "application", "dependencies": [{"package": "BetterFit"}]}
            for name in ["BetterFitApp", "BetterFitWatch"]
        }}
        self.project["targets"]["UITests"] = {
            "type": "bundle.ui-testing", "dependencies": [{"target": "BetterFitApp"}]
        }
        self.package = {
            "targets": [{"name": "HealthSummaryCLI", "type": "executable"}],
            "products": [{"type": {"executable": None}, "targets": ["HealthSummaryCLI"]}],
        }
        self.write("Apps/iOS/BetterFitApp/View.swift", "import SwiftUI\nimport BetterFit\n")
        self.write("Sources/BetterFit/Model.swift", "import Foundation\n")

    def write(self, name, source):
        path = self.root / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(source)

    def check(self):
        return boundary.check(self.root, self.project, self.package)

    def test_current_layout_and_explicit_library_product_pass(self):
        self.assertEqual(self.check(), [])
        self.project["targets"]["BetterFitWatch"]["dependencies"][0]["product"] = "BetterFit"
        self.assertEqual(self.check(), [])

    def test_rejects_wrong_additional_and_missing_app_dependencies(self):
        for dependencies in [
            [], [{"package": "Other"}], [{"target": "HealthSummaryCLI"}],
            [{"package": "BetterFit", "product": "health-summary"}],
            [{"package": "BetterFit", "products": ["BetterFit", "health-summary"]}],
            [{"package": "BetterFit"}, {"sdk": "UIKit.framework"}],
        ]:
            for name in ["BetterFitApp", "BetterFitWatch"]:
                with self.subTest(dependencies=dependencies, target=name):
                    original = copy.deepcopy(self.project)
                    self.project["targets"][name]["dependencies"] = dependencies
                    self.assertIn(f"{name} must depend only", self.check()[0])
                    self.project = original

    def test_checks_new_app_targets_and_missing_expected_apps(self):
        self.project["targets"]["ExtraApp"] = {"type": "application"}
        self.assertIn("ExtraApp", self.check()[0])
        del self.project["targets"]["BetterFitWatch"]
        self.assertIn("expected both", self.check()[0])

    def test_discovers_command_targets_in_manifest(self):
        self.package["targets"].append({"name": "FutureCLI", "type": "executable"})
        self.write("Apps/iOS/BetterFitWatchApp/View.swift", "@testable import FutureCLI\n")
        self.write("Apps/iOS/BetterFitAppUITests/Test.swift", "import struct HealthSummaryCLI.Options\n")
        errors = self.check()
        self.assertEqual(len(errors), 2)
        self.assertTrue(any("FutureCLI" in error for error in errors))
        self.assertTrue(any("HealthSummaryCLI" in error for error in errors))

    def test_rejects_ui_imports_even_in_conditional_code(self):
        for module in boundary.UI_MODULES:
            with self.subTest(module=module):
                self.write("Sources/BetterFit/Model.swift", f"#if canImport({module})\n  import {module}\n#endif\n")
                self.assertEqual(self.check(), [
                    f"Sources/BetterFit/Model.swift:2: forbidden import {module}"
                ])

    def test_ignores_comments_and_strings_but_finds_attributed_and_scoped_imports(self):
        self.assertEqual(boundary.imports('''// import UIKit
/* import AppKit
import SwiftUI */
let sample = "import WatchKit"
let multiline = """
import Charts
"""
@_exported import SwiftUI
public import class UIKit.UIView
'''), [("SwiftUI", 8), ("UIKit", 9)])

    def test_missing_source_trees_fail(self):
        (self.root / "Sources/BetterFit/Model.swift").unlink()
        self.assertIn("Sources/BetterFit: expected Swift sources", self.check())
