#!/usr/bin/env python3
"""Run a BetterFit App Store operation from GitHub Actions."""

import base64
from contextlib import ExitStack, contextmanager
import hashlib
import json
import os
from pathlib import Path
import plistlib
import secrets
import shlex
import shutil
import subprocess
import sys
from tempfile import TemporaryDirectory
from uuid import UUID

from app_store_release import ACTIONS
from testflight_archive import validate_versions


ASC_URL = ("https://github.com/rorkai/App-Store-Connect-CLI/releases/download/"
           "7.14.0/asc_7.14.0_macOS_arm64")
ASC_SHA256 = "b52aed7d3aa89804d2622d4c1d2ea64e74fdb8c6bf99e0cbab85ee810fc2d153"
API_SETTINGS = ("ASC_KEY_ID", "ASC_ISSUER_ID", "ASC_PRIVATE_KEY_B64")
BUILD_SETTINGS = {
    "APP_STORE_CERTIFICATE_B64", "APP_STORE_CERTIFICATE_PASSWORD", "APP_STORE_PROFILE_B64",
    "APP_STORE_SUPABASE_URL", "APP_STORE_SUPABASE_ANON_KEY",
}


def required(environment, key):
    value = environment.get(key)
    if not value:
        raise ValueError(f"Set {key} in the app-store environment.")
    return value


def install_asc(directory, environment):
    executable = directory / "asc"
    subprocess.run(
        ["curl", "--fail", "--silent", "--show-error", "--location", "--retry", "3",
         "--output", str(executable), ASC_URL],
        env=environment, check=True,
    )
    with executable.open("rb") as binary:
        digest = hashlib.file_digest(binary, "sha256").hexdigest()
    if digest != ASC_SHA256:
        raise ValueError("App Store Connect CLI checksum mismatch.")
    executable.chmod(0o700)


def security(environment, *args, check=True):
    result = subprocess.run(["security", *args], env=environment, capture_output=True)
    if check and result.returncode:
        # Neither the command's credential arguments nor its output belong in the log.
        raise ValueError(f"Signing setup failed during security {args[0]}.")
    return result.stdout


def decode_setting(settings, key):
    value = required(settings, key)
    try:
        return base64.b64decode("".join(value.split()), validate=True)
    except ValueError:
        raise ValueError(f"{key} must contain a base64-encoded signing file.") from None


@contextmanager
def signing_profile(directory, profiles, settings, environment):
    with TemporaryDirectory(prefix="signing-", dir=directory) as signing_directory, ExitStack() as cleanup:
        signing = Path(signing_directory)
        certificate = signing / "distribution.p12"
        profile = signing / "app-store.mobileprovision"
        certificate.write_bytes(decode_setting(settings, "APP_STORE_CERTIFICATE_B64"))
        signed_profile = decode_setting(settings, "APP_STORE_PROFILE_B64")
        profile.write_bytes(signed_profile)
        profile_info = security(environment, "cms", "-D", "-i", str(profile))
        profile_id = str(UUID(plistlib.loads(profile_info)["UUID"])).upper()

        password = secrets.token_hex(32)
        if environment.get("GITHUB_ACTIONS") == "true":
            print(f"::add-mask::{password}", flush=True)
        keychain = str(signing / "betterfit.keychain-db")
        security(environment, "create-keychain", "-p", password, keychain)
        cleanup.callback(security, environment, "delete-keychain", keychain, check=False)
        security(environment, "set-keychain-settings", "-lut", "3600", keychain)
        security(environment, "unlock-keychain", "-p", password, keychain)
        security(
            environment, "import", str(certificate), "-k", keychain,
            "-P", settings.get("APP_STORE_CERTIFICATE_PASSWORD", ""),
            "-T", "/usr/bin/codesign", "-T", "/usr/bin/security",
        )
        certificate.unlink()
        security(
            environment, "set-key-partition-list", "-S", "apple-tool:,apple:",
            "-s", "-k", password, keychain,
        )
        original = shlex.split(security(environment, "list-keychains", "-d", "user").decode())
        security(environment, "list-keychains", "-d", "user", "-s", keychain, *original)
        cleanup.callback(security, environment, "list-keychains", "-d", "user", "-s", *original, check=False)

        profiles.mkdir(parents=True, exist_ok=True)
        installed = profiles / f"{profile_id}.mobileprovision"
        if installed.exists():
            if installed.read_bytes() != signed_profile:
                raise ValueError("A different provisioning profile already uses this UUID.")
        else:
            installed.write_bytes(signed_profile)
            cleanup.callback(installed.unlink, missing_ok=True)
        yield profile_id


def archive_ipa(directory, version, build, backend, settings, environment):
    team = required(settings, "APPLE_TEAM_ID")
    if not shutil.which("xcodegen", path=environment.get("PATH")):
        subprocess.run(["mise", "run", "ios:setup:ci"], env=environment, check=True)
    config_args = []
    if backend == "supabase":
        configuration = directory / "backend.json"
        configuration.write_text(json.dumps({
            "SUPABASE_URL": required(settings, "APP_STORE_SUPABASE_URL"),
            "SUPABASE_ANON_KEY": required(settings, "APP_STORE_SUPABASE_ANON_KEY"),
        }))
        config_args = ["--public-config", str(configuration)]

    output = directory / "release"
    profiles = Path.home() / "Library/Developer/Xcode/UserData/Provisioning Profiles"
    with signing_profile(directory, profiles, settings, environment) as profile_id:
        subprocess.run(
            ["mise", "run", "ios:archive", "--", "--backend", backend, *config_args,
             "--version", version, "--build", build, "--team", team,
             "--app-store-profile", profile_id, "--output", str(output)],
            env=environment, check=True,
        )
        with (output / "export.log").open("wb") as log:
            result = subprocess.run(
                ["xcodebuild", "-exportArchive", "-archivePath", str(output / "BetterFit.xcarchive"),
                 "-exportPath", str(output / "export"),
                 "-exportOptionsPlist", str(output / "ExportOptions.plist")],
                env=environment, stdout=log, stderr=subprocess.STDOUT,
            )
        if result.returncode:
            raise ValueError("Signed IPA export failed. Check the Apple Distribution certificate and profile.")
    ipa = output / "export/BetterFitApp.ipa"
    if not ipa.is_file():
        raise ValueError("Xcode did not export BetterFitApp.ipa.")
    return ipa


def operate(action, version, build, environment, ipa=None):
    command = [sys.executable, "-B", str(Path(__file__).with_name("app_store_release.py")),
               action, "--version", version, "--build", build]
    if ipa is not None:
        command.extend(["--ipa", str(ipa)])
    subprocess.run(command, env=environment, check=True)


def run(settings):
    action = required(settings, "RELEASE_ACTION")
    version = required(settings, "RELEASE_VERSION")
    build = required(settings, "RELEASE_BUILD")
    validate_versions(version, build)
    if action not in ACTIONS:
        raise ValueError(f"Unknown App Store action {action}.")
    credentials = {key: required(settings, key) for key in API_SETTINGS}
    tools = {
        key: value for key, value in settings.items()
        if key not in BUILD_SETTINGS and not key.startswith("ASC_")
    }
    with TemporaryDirectory(prefix="betterfit-app-store-", dir=settings.get("RUNNER_TEMP")) as temporary:
        directory = Path(temporary)
        install_asc(directory, tools)
        api = {
            **tools, **credentials, "PATH": f"{directory}{os.pathsep}{tools.get('PATH', os.defpath)}",
            "ASC_KEY_TYPE": "team", "ASC_BYPASS_KEYCHAIN": "1", "DO_NOT_TRACK": "1",
        }
        ipa = None
        if action == "upload-and-attach":
            backend = required(settings, "RELEASE_BACKEND")
            if backend not in {"guest", "supabase"}:
                raise ValueError("Select the guest or supabase backend.")
            operate("status", version, build, api)
            ipa = archive_ipa(directory, version, build, backend, settings, tools)
        operate(action, version, build, api, ipa)


def main():
    try:
        run(os.environ)
    except subprocess.CalledProcessError:
        print("App Store CI command failed. See the operation summary above.", file=sys.stderr)
        return 1
    except (OSError, ValueError, KeyError, plistlib.InvalidFileException) as error:
        print(f"App Store CI failed: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
