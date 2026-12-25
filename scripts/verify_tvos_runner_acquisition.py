#!/usr/bin/env python3
"""Verify that a trusted hosted Apple job was canceled before runner acquisition."""

import argparse
import json
import re
import subprocess


REPOSITORY = "snapetech-org/pleazyng"
APPLE_JOBS = {
    "Build tvOS developer package (arm64)",
    "build-macos",
    "build-ios",
    "Release CI / Apple native reliability (macOS)",
    "Release CI / Apple native reliability (iOS)",
    "Release CI / Apple native reliability (tvOS)",
    "Intel macOS isolation under Rosetta",
}
TVOS_JOBS = {
    "Build tvOS developer package (arm64)",
    "Release CI / Apple native reliability (tvOS)",
}
HOSTED_APPLE_LABELS = {"macos-26", "macos-26-intel", "xcode-27"}
HOSTED_ACQUISITION_ANNOTATION = (
    "The job was not acquired by Runner of type hosted even after multiple attempts"
)


def _is_platform_output_job(name):
    if not isinstance(name, str):
        return False
    return name.startswith((
        "build-",
        "Build Windows (",
        "linux-bundle",
        "assemble-linux-arm64",
        "package-windows",
        "windows-msix",
        "windows-store-native",
        "windows-chocolatey",
    ))


class RunnerAcquisitionError(RuntimeError):
    pass


def gh_api(path):
    result = subprocess.run(["gh", "api", path], capture_output=True, text=True)
    if result.returncode:
        raise RunnerAcquisitionError(result.stderr.strip() or "GitHub API request failed")
    try:
        return json.loads(result.stdout)
    except json.JSONDecodeError as error:
        raise RunnerAcquisitionError("GitHub returned invalid runner-acquisition evidence") from error


def verify_unacquired_hosted_apple_run(run_id, expected_sha, version, *, action="release",
                                      candidate_ref=None,
                                      repository=REPOSITORY):
    """Return immutable failure evidence, or reject a run that could have built on a runner."""
    if (repository != REPOSITORY or not str(run_id).isdigit()
            or not re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+", str(version))
            or action not in {"build", "release"}):
        raise RunnerAcquisitionError("Runner retry requires exact trusted run, source, version, and action identities")
    if candidate_ref is not None:
        candidate = re.fullmatch(
            rf"v?{re.escape(str(version))}-candidate\.([0-9a-f]{{40}})", str(candidate_ref)
        )
        if candidate is None:
            raise RunnerAcquisitionError("Runner retry candidate does not match the exact release version")
        if expected_sha and expected_sha != candidate.group(1):
            raise RunnerAcquisitionError("Runner retry candidate and source SHA disagree")
        expected_sha = candidate.group(1)
    if not re.fullmatch(r"[0-9a-f]{40}", str(expected_sha)):
        raise RunnerAcquisitionError("Runner retry requires an exact 40-character source SHA")

    run = gh_api(f"repos/{repository}/actions/runs/{run_id}")
    expected_title = (
        re.fullmatch(
            rf"action:build:pool:(?:hybrid|public|private):mode:release:version:{re.escape(version)}",
            str(run.get("display_title", "")),
        )
        if action == "build" else re.fullmatch(
            rf"action:release:pool:(?:hybrid|public|private):tag:v{re.escape(version)}",
            str(run.get("display_title", "")),
        )
    )
    if (run.get("id") != int(run_id) or run.get("event") != "workflow_dispatch"
            or run.get("head_branch") != "main"
            or run.get("head_repository", {}).get("full_name") != repository
            or run.get("path", "").split("@")[0] != ".github/workflows/build.yml"
            or run.get("status") != "completed" or run.get("conclusion") not in {"failure", "cancelled"}
            or run.get("head_sha") != expected_sha or expected_title is None
            or type(run.get("run_attempt")) is not int or run["run_attempt"] < 1):
        raise RunnerAcquisitionError("Source run is not a failed trusted-main release build for this exact commit")

    jobs_response = gh_api(
        f"repos/{repository}/actions/runs/{run_id}/attempts/{run['run_attempt']}/jobs?per_page=100"
    )
    jobs = jobs_response.get("jobs")
    if (not isinstance(jobs, list) or jobs_response.get("total_count", len(jobs)) != len(jobs)
            or any(not isinstance(job, dict) for job in jobs)):
        raise RunnerAcquisitionError("Source run job inventory is incomplete")

    apple_jobs = [job for job in jobs if job.get("name") in APPLE_JOBS]
    unacquired_apple_jobs = [
        job for job in apple_jobs
        if (job.get("status") == "completed" and job.get("conclusion") == "cancelled"
            and isinstance(job.get("labels"), list)
            and bool(HOSTED_APPLE_LABELS.intersection(job["labels"]))
            and job.get("runner_id") in (None, 0) and job.get("runner_name") in (None, "")
            and isinstance(job.get("steps"), list) and not job["steps"])
    ]
    if not unacquired_apple_jobs:
        raise RunnerAcquisitionError("Apple was not proven canceled before hosted runner acquisition")

    # A root cancellation also leaves queued Apple jobs with no runner and no
    # steps. Accept only jobs GitHub independently annotated as unable to
    # acquire a hosted runner, so the retry cannot be triggered by a manual
    # cancellation of an untouched queue entry.
    annotated_apple_jobs = []
    for job in unacquired_apple_jobs:
        check_run_url = job.get("check_run_url")
        check_run_match = re.fullmatch(
            rf"https://api\.github\.com/repos/{re.escape(repository)}/check-runs/([0-9]+)",
            str(check_run_url or ""),
        )
        if check_run_match is None:
            continue
        annotations = gh_api(
            f"repos/{repository}/check-runs/{check_run_match.group(1)}/annotations?per_page=100"
        )
        if not isinstance(annotations, list):
            continue
        if any(
            isinstance(annotation, dict)
            and annotation.get("annotation_level") == "failure"
            and annotation.get("message") == HOSTED_ACQUISITION_ANNOTATION
            for annotation in annotations
        ):
            annotated_apple_jobs.append(job)
    if not annotated_apple_jobs:
        raise RunnerAcquisitionError(
            "Apple runner was unassigned, but GitHub did not annotate hosted runner-acquisition failure"
        )
    annotated_apple_jobs.sort(
        key=lambda job: job.get("name") != "Release CI / Apple native reliability (tvOS)"
    )

    unrelated = []
    release_assemblies = []
    unacquired_apple_ids = {job.get("id") for job in annotated_apple_jobs}
    incomplete_platform_outputs = any(
        job.get("name") not in APPLE_JOBS
        and _is_platform_output_job(job.get("name"))
        and not (job.get("status") == "completed"
                 and job.get("conclusion") in {"success", "skipped"})
        for job in jobs
    )
    requires_full_matrix_retry = len(annotated_apple_jobs) > 1 or incomplete_platform_outputs or any(
        job.get("id") not in unacquired_apple_ids
        and not (job.get("status") == "completed"
                 and job.get("conclusion") in {"success", "skipped"})
        for job in apple_jobs
    )
    cancelled_unit_shards = any(
        isinstance(job.get("name"), str)
        and job["name"].startswith("Release CI / Flutter unit and widget tests (")
        and job.get("status") == "completed" and job.get("conclusion") == "cancelled"
        for job in jobs
    )
    for job in jobs:
        if job.get("name") == "create-release":
            release_assemblies.append(job)
            if job.get("status") == "completed" and job.get("conclusion") == "skipped":
                continue
            if (job.get("status") == "completed" and job.get("conclusion") == "cancelled"
                    and job.get("runner_id") in (None, 0) and job.get("runner_name") in (None, "")
                    and isinstance(job.get("steps"), list) and not job["steps"]):
                continue
            unrelated.append("create-release started before retry")
            continue
        if job.get("id") in unacquired_apple_ids or (job.get("status") == "completed"
                                                     and job.get("conclusion") in {"success", "skipped"}):
            continue
        if (job.get("name") in APPLE_JOBS and run.get("conclusion") == "cancelled"
                and job.get("status") == "completed" and job.get("conclusion") == "cancelled"):
            continue
        if (run.get("conclusion") == "cancelled"
                and job.get("status") in {"queued", "pending", "requested", "waiting"}
                and job.get("conclusion") in (None, "")
                and job.get("runner_id") in (None, 0)
                and job.get("runner_name") in (None, "")
                and isinstance(job.get("steps"), list) and not job["steps"]):
            # A canceled root can leave never-started jobs in queued/pending
            # state. A full retry rebuilds them; they are not runner-failure
            # evidence and can never trigger recovery by themselves.
            continue
        if (run.get("conclusion") == "cancelled" and job.get("status") == "completed"
                and job.get("conclusion") == "cancelled"):
            # A full retry rebuilds all outputs, so jobs stopped by the root
            # cancellation do not have to be artifact-reuse candidates.
            continue
        if (run.get("conclusion") == "cancelled" and job.get("name") == "Release CI / Unit Tests"
                and job.get("status") == "completed" and job.get("conclusion") == "failure"):
            failed_steps = [step for step in job.get("steps", [])
                            if isinstance(step, dict) and step.get("conclusion") == "failure"]
            if (cancelled_unit_shards and len(failed_steps) == 1
                    and str(failed_steps[0].get("name", "")).startswith("Run test ")):
                continue
        unrelated.append(job.get("name", "unnamed job"))
    if action == "release" and (len(release_assemblies) != 1
                                  or release_assemblies[0].get("conclusion") not in {"skipped", "cancelled"}):
        unrelated.append("release assembly is not safely stopped")
    if unrelated:
        raise RunnerAcquisitionError(
            "Source run has other incomplete or failed jobs: " + ", ".join(unrelated)
        )
    return {
        "run_id": int(run_id),
        "run_attempt": run["run_attempt"],
        "source_sha": expected_sha,
        "version": version,
        "action": action,
        "apple_job_id": annotated_apple_jobs[0]["id"],
        "apple_job_name": annotated_apple_jobs[0]["name"],
        "labels": annotated_apple_jobs[0]["labels"],
        "runner_id": annotated_apple_jobs[0].get("runner_id"),
        "unacquired_apple_job_ids": [job.get("id") for job in annotated_apple_jobs],
        "requires_full_matrix_retry": requires_full_matrix_retry,
        "steps": 0,
    }


def verify_unacquired_hosted_tvos_run(run_id, expected_sha, version, **kwargs):
    """Backward-compatible tvOS-only acquisition proof."""
    proof = verify_unacquired_hosted_apple_run(run_id, expected_sha, version, **kwargs)
    if proof["apple_job_name"] not in TVOS_JOBS:
        raise RunnerAcquisitionError("tvOS was not proven canceled before hosted runner acquisition")
    return proof


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--run-id", required=True)
    parser.add_argument("--source-sha", default="")
    parser.add_argument("--candidate-ref")
    parser.add_argument("--version", required=True)
    parser.add_argument("--action", choices=("build", "release"), default="release")
    args = parser.parse_args()
    proof = verify_unacquired_hosted_apple_run(
        args.run_id, args.source_sha, args.version, action=args.action,
        candidate_ref=args.candidate_ref,
    )
    print(json.dumps(proof, sort_keys=True))


if __name__ == "__main__":
    main()
