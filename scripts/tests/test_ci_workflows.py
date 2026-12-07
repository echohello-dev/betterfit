from pathlib import Path
import sys
import unittest


sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from check_ci_workflows import violations


class CIWorkflowTests(unittest.TestCase):
    def errors(self, *steps):
        workflow = {"jobs": {"release": {"steps": steps}}}
        return list(violations("release.yml", workflow, {"ios:app-store", "test"}))

    def test_allows_actions_and_existing_mise_tasks(self):
        self.assertEqual(self.errors(
            {"uses": "actions/checkout@v7", "with": {"persist-credentials": False}},
            {"run": "mise run ios:app-store"},
        ), [])

    def test_rejects_inline_shell_and_chained_commands(self):
        for command in ["echo hello", "mise run test\necho hello", "mise run test && echo hello",
                        "mise run test -- ${{ inputs.arguments }}"]:
            with self.subTest(command=command):
                self.assertEqual(self.errors({"name": "Run tests", "run": command}), [
                    "release.yml / release / Run tests: use a single mise run <task> command",
                ])

    def test_rejects_unknown_tasks(self):
        self.assertEqual(self.errors({"run": "mise run missing"}), [
            "release.yml / release / step 1: mise task missing is missing from mise.toml",
        ])

    def test_requires_checkout_credentials_to_be_ephemeral(self):
        self.assertEqual(self.errors({"uses": "actions/checkout@v7"}), [
            "release.yml / release / step 1: set actions/checkout persist-credentials to false",
        ])

    def test_rejects_write_permissions_and_custom_secrets_on_pr_triggers(self):
        workflow = {
            "on": {"pull_request": {}},
            "permissions": {"contents": "write"},
            "jobs": {"release": {
                "environment": "app-store",
                "steps": [{"env": {"TOKEN": "${{ secrets.RELEASE_KEY }}"}, "run": "mise run ios:app-store"}],
            }},
        }
        self.assertEqual(list(violations("release.yml", workflow, {"ios:app-store"})), [
            "release.yml: PR-triggered workflows must use read-only token permissions",
            "release.yml / release: custom secrets require an environment and a trusted trigger",
        ])

    def test_secret_job_cannot_upload_public_artifacts(self):
        workflow = {
            "on": "workflow_dispatch",
            "jobs": {"release": {
                "environment": "app-store",
                "steps": [
                    {"env": {"TOKEN": "${{ secrets.RELEASE_KEY }}"}, "run": "mise run ios:app-store"},
                    {"uses": "actions/upload-artifact@v7", "with": {"include-hidden-files": True}},
                ],
            }},
        }
        self.assertEqual(list(violations("release.yml", workflow, {"ios:app-store"})), [
            "release.yml / release / step 2: jobs that receive custom secrets must not upload public artifacts",
            "release.yml / release / step 2: keep hidden files out of public artifacts",
        ])

    def test_github_token_can_be_passed_to_an_action(self):
        self.assertEqual(self.errors({
            "uses": "googleapis/release-please-action@v4", "with": {"token": "${{ secrets.GITHUB_TOKEN }}"},
        }), [])

    def test_rejects_serialising_all_secrets_even_in_a_protected_environment(self):
        workflow = {
            "on": "workflow_dispatch",
            "jobs": {"release": {
                "environment": "app-store",
                "steps": [{"env": {"KEYS": "${{ toJSON(secrets) }}"}, "run": "mise run ios:app-store"}],
            }},
        }
        self.assertEqual(list(violations("release.yml", workflow, {"ios:app-store"})), [
            "release.yml / release / step 1: pass named secrets individually",
        ])
