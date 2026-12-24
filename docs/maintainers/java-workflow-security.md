# Java toolchains in GitHub Actions

All `actions/setup-java` steps must use the pinned v6.3.0 action, Microsoft OpenJDK, `force-download: true`, and `verify-signature: true`. Preserve each job's Java major version and native runner architecture.

The forced download makes the action validate the downloaded package instead of trusting a preinstalled or cached JDK. Signature enforcement makes an unavailable or invalid vendor signature fail the job. The shared build-workflow guard checks every workflow that invokes `actions/setup-java`.

This policy was applied on 2026-12-24 after a required Android CI job failed while the Adoptium API returned its temporary-offline incident page and HTTP 403. The [StepSecurity incident report](https://www.stepsecurity.io/blog/adoptium-ci-compromise) describes the compromise investigation and recommends enforcing JDK signatures for `actions/setup-java` v6. Microsoft OpenJDK keeps the same Java major versions and supports the Linux, macOS, and Windows x64/ARM64 routes used here. See Microsoft's [current package and signature downloads](https://learn.microsoft.com/en-us/java/openjdk/download) and the [`setup-java` signature verification documentation](https://github.com/actions/setup-java#download-integrity-and-signatures).

Keep the Microsoft distribution and strict signature check until Adoptium publishes a verified incident resolution and the project deliberately requalifies its package source. Do not remove `force-download` or weaken signature verification to make a workflow pass.
