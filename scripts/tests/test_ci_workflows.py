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
            {"uses": "actions/checkout@v7"},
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
