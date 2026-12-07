import contextlib
from io import StringIO
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch


sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import app_store_release as release


class AppStoreReleaseTests(unittest.TestCase):
    def setUp(self):
        self.store_version = {
            "id": "version-id",
            "attributes": {"appVersionState": "PREPARE_FOR_SUBMISSION", "releaseType": "MANUAL"},
            "relationships": {"build": {"data": {"id": "build-3"}}},
        }
        self.build = {
            "id": "build-3",
            "attributes": {"processingState": "VALID", "buildAudienceType": "APP_STORE_ELIGIBLE"},
        }
        for name, result in [("find_version", self.store_version), ("find_build", self.build), ("asc", {})]:
            patcher = patch.object(release, name, return_value=result)
            setattr(self, name, patcher.start())
            self.addCleanup(patcher.stop)

    def run_release(self, action, ipa=None):
        with contextlib.redirect_stdout(StringIO()):
            release.run(action, "2026.12.0", "3", ipa)

    def test_upload_and_attach_uses_the_uploaded_build_number(self):
        self.find_version.side_effect = [
            {**self.store_version, "relationships": {"build": {"data": {"id": "build-2"}}}},
            self.store_version,
        ]
        self.find_build.side_effect = [None, self.build]
        with tempfile.TemporaryDirectory() as directory:
            ipa = Path(directory) / "BetterFitApp.ipa"
            ipa.touch()
            self.run_release("upload-and-attach", ipa)
            self.assertEqual(self.asc.call_args_list[0].args, (
                "builds", "upload", "--app", release.BUNDLE_ID, "--ipa", str(ipa), "--platform", "IOS",
                "--version", "2026.12.0", "--build-number", "3", "--if-exists", "skip",
            ))
        self.assertEqual(self.asc.call_args_list[1].args, (
            "versions", "attach-build", "--version-id", "version-id",
            "--build-number", "3", "--wait", "--timeout", "20m",
        ))

    def test_upload_rerun_with_attached_build_does_not_mutate(self):
        self.run_release("upload-and-attach")
        self.asc.assert_not_called()

    def test_submit_checks_exact_build_and_previews_review_items(self):
        self.asc.side_effect = [{"reviewItems": [{"type": "appStoreVersions", "named": True}]}, {}]
        self.run_release("submit")
        args = ("review", "submit", "--version-id", "version-id", "--build-id", "build-3")
        self.assertEqual([call.args for call in self.asc.call_args_list], [
            (*args, "--dry-run"), (*args, "--confirm"),
        ])

    def test_submit_does_not_send_other_draft_items(self):
        self.asc.return_value = {"reviewItems": [{"type": "subscriptionVersions", "named": False}]}
        with self.assertRaisesRegex(ValueError, "also contains other items"):
            self.run_release("submit")
        self.assertEqual(self.asc.call_count, 1)

    def test_release_refuses_an_unapproved_version_or_a_different_build(self):
        with self.assertRaisesRegex(ValueError, "Apple's approval"):
            self.run_release("release")
        self.store_version["attributes"]["appVersionState"] = "PENDING_DEVELOPER_RELEASE"
        self.store_version["relationships"]["build"]["data"]["id"] = "build-2"
        with self.assertRaisesRegex(ValueError, "Attach"):
            self.run_release("release")
        self.asc.assert_not_called()

    def test_release_requests_publication_for_the_approved_version(self):
        self.store_version["attributes"]["appVersionState"] = "PENDING_DEVELOPER_RELEASE"
        self.run_release("release")
        self.asc.assert_called_once_with("versions", "release", "--version-id", "version-id", "--confirm")


class AppStoreCLILoggingTests(unittest.TestCase):
    def test_tool_output_with_derived_credentials_stays_out_of_logs(self):
        private_value = "fixture-derived-upload-token"
        script = Path(release.__file__)
        with tempfile.TemporaryDirectory() as directory:
            cli = Path(directory) / "asc"
            cli.write_text(f"""#!/bin/sh
printf '%s\n' '{private_value}' >&2
if [ "$ASC_FIXTURE_FAIL" = 1 ]; then
    printf '%s\n' '{private_value}'
    exit 7
fi
case "$1" in
    versions) echo '{{"data":[{{"id":"draft","attributes":{{"versionString":"2026.12.0","appVersionState":"PREPARE_FOR_SUBMISSION","token":"{private_value}"}}}}]}}' ;;
    builds) echo '{{"data":[]}}' ;;
esac
""")
            cli.chmod(0o700)
            for fail, expected in [("0", 0), ("1", 1)]:
                with self.subTest(fail=fail):
                    result = subprocess.run(
                        [sys.executable, "-B", str(script), "status", "--version", "2026.12.0", "--build", "3"],
                        env={**os.environ, "PATH": f"{directory}{os.pathsep}{os.environ['PATH']}", "ASC_FIXTURE_FAIL": fail},
                        capture_output=True, text=True,
                    )
                    self.assertEqual(result.returncode, expected, result.stderr)
                    self.assertNotIn(private_value, result.stdout + result.stderr)
                    if expected:
                        self.assertIn("returned non-zero exit status 7", result.stderr)


if __name__ == "__main__":
    unittest.main()
