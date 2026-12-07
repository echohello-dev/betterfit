from contextlib import nullcontext, redirect_stdout
from io import StringIO
import json
from pathlib import Path
import plistlib
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch


sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import app_store_ci as ci


class AppStoreCITests(unittest.TestCase):
    settings = {
        "RELEASE_VERSION": "2026.12.0",
        "RELEASE_BUILD": "3",
        "ASC_KEY_ID": "fixture-key-id",
        "ASC_ISSUER_ID": "fixture-issuer",
        "ASC_PRIVATE_KEY_B64": "fixture-api-key",
        "APP_STORE_CERTIFICATE_B64": "Zml4dHVyZS1wMTI=",
        "APP_STORE_CERTIFICATE_PASSWORD": "fixture-certificate-password",
        "APP_STORE_PROFILE_B64": "Zml4dHVyZS1wcm9maWxl",
    }

    def test_upload_orders_preflight_archive_and_attachment_and_scopes_credentials(self):
        actions = []
        ipa = Path("BetterFitApp.ipa")

        def archive(*args):
            build_environment = args[-1]
            self.assertTrue(set(ci.API_SETTINGS).isdisjoint(build_environment))
            self.assertTrue(ci.BUILD_SETTINGS.isdisjoint(build_environment))
            actions.append("archive")
            return ipa

        def api(action, version, build, environment, package=None):
            self.assertEqual((version, build), ("2026.12.0", "3"))
            self.assertEqual(environment["ASC_PRIVATE_KEY_B64"], "fixture-api-key")
            self.assertTrue(ci.BUILD_SETTINGS.isdisjoint(environment))
            self.assertEqual(package, ipa if action == "upload-and-attach" else None)
            actions.append(action)

        with (
            patch.object(ci, "install_asc") as install,
            patch.object(ci, "archive_ipa", side_effect=archive),
            patch.object(ci, "operate", side_effect=api),
        ):
            ci.run({**self.settings, "RELEASE_ACTION": "upload-and-attach", "RELEASE_BACKEND": "guest"})
        self.assertEqual(actions, ["status", "archive", "upload-and-attach"])
        self.assertTrue(set(ci.API_SETTINGS).isdisjoint(install.call_args.args[1]))
        self.assertTrue(ci.BUILD_SETTINGS.isdisjoint(install.call_args.args[1]))

    def test_attach_existing_build_does_not_import_signing_credentials(self):
        with (
            patch.object(ci, "install_asc"),
            patch.object(ci, "archive_ipa") as archive,
            patch.object(ci, "operate") as apply,
        ):
            ci.run({**self.settings, "RELEASE_ACTION": "attach"})
        archive.assert_not_called()
        self.assertEqual(apply.call_args.args[:3], ("attach", "2026.12.0", "3"))

    def test_checksum_failure_prevents_cli_execution(self):
        with tempfile.TemporaryDirectory() as temporary, patch.object(ci.subprocess, "run") as download:
            directory = Path(temporary)
            binary = directory / "asc"
            binary.write_bytes(b"unexpected binary")
            with self.assertRaisesRegex(ValueError, "checksum mismatch"):
                ci.install_asc(directory, {})
            download.assert_called_once()
            self.assertEqual(binary.stat().st_mode & 0o111, 0)

    def test_archive_uses_cloud_config_file_and_keeps_raw_export_output_private(self):
        settings = {
            "APPLE_TEAM_ID": "ABCDEFGHIJ",
            "APP_STORE_SUPABASE_URL": "https://example.supabase.co",
            "APP_STORE_SUPABASE_ANON_KEY": "sb_publishable_fixture",
        }
        environment = {"PATH": "/fixture"}
        with tempfile.TemporaryDirectory() as temporary:
            directory = Path(temporary)
            output = directory / "release"
            ipa = output / "export/BetterFitApp.ipa"

            def invoke(args, **kwargs):
                self.assertEqual(kwargs["env"], environment)
                if args[0] == "mise":
                    config = Path(args[args.index("--public-config") + 1])
                    self.assertEqual(json.loads(config.read_text()), {
                        "SUPABASE_URL": settings["APP_STORE_SUPABASE_URL"],
                        "SUPABASE_ANON_KEY": settings["APP_STORE_SUPABASE_ANON_KEY"],
                    })
                    self.assertNotIn(settings["APP_STORE_SUPABASE_ANON_KEY"], args)
                    output.mkdir()
                else:
                    self.assertEqual(kwargs["stderr"], subprocess.STDOUT)
                    kwargs["stdout"].write(b"fixture signing output")
                    ipa.parent.mkdir()
                    ipa.touch()
                return subprocess.CompletedProcess(args, 0)

            with (
                patch.object(ci.shutil, "which", return_value="/fixture/xcodegen"),
                patch.object(ci, "signing_profile", return_value=nullcontext("profile-id")),
                patch.object(ci.subprocess, "run", side_effect=invoke),
                redirect_stdout(StringIO()) as log,
            ):
                self.assertEqual(
                    ci.archive_ipa(directory, "2026.12.0", "3", "supabase", settings, environment), ipa,
                )
                self.assertNotIn("fixture signing output", log.getvalue())

    def test_tool_failure_does_not_report_tool_output_or_arguments(self):
        result = subprocess.CompletedProcess("security", 1, b"", b"fixture-certificate-password")
        with patch.object(ci.subprocess, "run", return_value=result):
            with self.assertRaisesRegex(ValueError, "^Signing setup failed during security import\\.$"):
                ci.security({}, "import", "-P", "fixture-certificate-password")

    def test_signing_keeps_generated_password_out_of_logs_and_cleans_up_on_failure(self):
        profile_id = "A0C785C1-3BFF-4C3B-917E-C128F5605A40"
        output = StringIO()
        calls = []

        def security(environment, *args, **kwargs):
            calls.append(args)
            if args[0] == "cms":
                return plistlib.dumps({"UUID": profile_id})
            if args[0] == "create-keychain":
                self.assertIn("fixture-generated-password", args)
                self.assertEqual(output.getvalue(), "")
            if args == ("list-keychains", "-d", "user"):
                return b'"/login.keychain-db"\n'
            return b""

        with (
            tempfile.TemporaryDirectory() as temporary,
            redirect_stdout(output),
            patch.object(ci, "security", side_effect=security),
            patch.object(ci.secrets, "token_hex", return_value="fixture-generated-password"),
        ):
            directory = Path(temporary)
            profiles = directory / "profiles"
            with self.assertRaisesRegex(RuntimeError, "archive failed"):
                with ci.signing_profile(directory, profiles, self.settings, {"GITHUB_ACTIONS": "true"}) as uuid:
                    self.assertEqual(uuid, profile_id)
                    self.assertTrue((profiles / f"{profile_id}.mobileprovision").is_file())
                    raise RuntimeError("archive failed")
            self.assertEqual(list(profiles.iterdir()), [])
            self.assertEqual(list(directory.glob("signing-*")), [])
        self.assertEqual(output.getvalue(), "")
        self.assertEqual(calls[-2], ("list-keychains", "-d", "user", "-s", "/login.keychain-db"))
        self.assertEqual(calls[-1][0], "delete-keychain")
