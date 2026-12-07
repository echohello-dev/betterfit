# /// script
# requires-python = ">=3.11"
# dependencies = ["pyyaml==6.0.3"]
# ///
"""Keep GitHub Actions run steps as single mise task invocations."""

from pathlib import Path
import re
import sys
import tomllib


MISE_TASK = re.compile(r"mise run ([a-zA-Z0-9_:-]+)")


def violations(path, workflow, tasks):
    for job_name, job in workflow.get("jobs", {}).items():
        for index, step in enumerate(job.get("steps", []), 1):
            if "run" not in step:
                continue
            command = step["run"]
            match = MISE_TASK.fullmatch(command) if isinstance(command, str) else None
            location = f"{path} / {job_name} / {step.get('name', f'step {index}')}"
            if match is None:
                yield f"{location}: use a single mise run <task> command"
            elif match[1] not in tasks:
                yield f"{location}: mise task {match[1]} is missing from mise.toml"


def main():
    import yaml

    root = Path(__file__).resolve().parents[1]
    with (root / "mise.toml").open("rb") as config:
        tasks = tomllib.load(config)["tasks"]
    errors = []
    for path in sorted((root / ".github/workflows").iterdir()):
        if path.suffix not in {".yaml", ".yml"}:
            continue
        relative = path.relative_to(root)
        try:
            workflow = yaml.safe_load(path.read_text())
            if not isinstance(workflow, dict) or not isinstance(workflow.get("jobs"), dict):
                errors.append(f"{relative}: expected a workflow jobs mapping")
                continue
            errors.extend(violations(relative, workflow, tasks))
        except yaml.YAMLError as error:
            errors.append(f"{relative}: {error}")
    if errors:
        print("\n".join(errors), file=sys.stderr)
        return 1
    print("GitHub Actions run steps use named mise tasks.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
