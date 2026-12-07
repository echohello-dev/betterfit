# /// script
# requires-python = ">=3.11"
# dependencies = ["pyyaml==6.0.3"]
# ///
"""Check GitHub Actions task and credential boundaries."""

from pathlib import Path
import re
import sys
import tomllib


MISE_TASK = re.compile(r"mise run ([a-zA-Z0-9_:-]+)")
EXPRESSION = re.compile(r"\$\{\{(.*?)\}\}", re.DOTALL)
GITHUB_TOKEN = re.compile(r"\bsecrets\s*\.\s*GITHUB_TOKEN\b", re.IGNORECASE)
PR_EVENTS = {"pull_request", "pull_request_target", "workflow_run"}


def expressions(value):
    if isinstance(value, dict):
        for item in value.values():
            yield from expressions(item)
    elif isinstance(value, list):
        for item in value:
            yield from expressions(item)
    elif isinstance(value, str):
        yield from EXPRESSION.findall(value)


def has_custom_secret(value):
    return any(
        re.search(r"\bsecrets\b", GITHUB_TOKEN.sub("", expression), re.IGNORECASE)
        for expression in expressions(value)
    )


def writes_to_github(permissions):
    return permissions == "write-all" or isinstance(permissions, dict) and "write" in permissions.values()


def violations(path, workflow, tasks):
    triggers = workflow.get("on", {})
    if isinstance(triggers, str):
        triggers = [triggers]
    from_pr = bool(PR_EVENTS.intersection(triggers))
    if from_pr and writes_to_github(workflow.get("permissions")):
        yield f"{path}: PR-triggered workflows must use read-only token permissions"
    if has_custom_secret(workflow.get("env")):
        yield f"{path}: scope custom secrets to steps in a protected environment"

    for job_name, job in workflow.get("jobs", {}).items():
        job_location = f"{path} / {job_name}"
        steps = job.get("steps", [])
        if from_pr and writes_to_github(job.get("permissions")):
            yield f"{job_location}: PR-triggered jobs must use read-only token permissions"
        if job.get("secrets") == "inherit" or has_custom_secret(job.get("env")):
            yield f"{job_location}: scope custom secrets to steps in a protected environment"
        credentials = has_custom_secret(job)
        if credentials and (from_pr or not job.get("environment")):
            yield f"{job_location}: custom secrets require an environment and a trusted trigger"

        for index, step in enumerate(steps, 1):
            step_location = f"{job_location} / step {index}"
            action = step.get("uses", "").split("@", 1)[0].lower()
            options = step.get("with", {})
            if any(re.search(r"\btojson\s*\(\s*secrets\b", expr, re.IGNORECASE) for expr in expressions(step)):
                yield f"{step_location}: pass named secrets individually"
            if action == "actions/checkout" and str(options.get("persist-credentials")).lower() != "false":
                yield f"{step_location}: set actions/checkout persist-credentials to false"
            if action == "actions/upload-artifact":
                if credentials:
                    yield f"{step_location}: jobs that receive custom secrets must not upload public artifacts"
                if str(options.get("include-hidden-files")).lower() == "true":
                    yield f"{step_location}: keep hidden files out of public artifacts"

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
            workflow = yaml.load(path.read_text(), Loader=yaml.BaseLoader)
            if not isinstance(workflow, dict) or not isinstance(workflow.get("jobs"), dict):
                errors.append(f"{relative}: expected a workflow jobs mapping")
                continue
            errors.extend(violations(relative, workflow, tasks))
        except yaml.YAMLError as error:
            line = f":{error.problem_mark.line + 1}" if getattr(error, "problem_mark", None) else ""
            errors.append(f"{relative}{line}: invalid workflow YAML")
    if errors:
        print("\n".join(errors), file=sys.stderr)
        return 1
    print("GitHub Actions task and credential checks passed.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
