# Google Play AI model delivery

**Status** — An isolated Android bundle passed packaging on 2026-12-21. Full release and Play device qualification are separate checks.

## Delivery behavior

The Google Play AAB includes two on-demand, data-only AI packs. Tensor G5 and G6 AOT models are separated into device-group variants, so the default variant for other devices is empty. The generic LiteRT NPU pack is requested only after the existing runtime capability probe selects a compatible JIT NPU provider. The selected model is copied to Pleazyng's private cache and checked against the manifest size and SHA-256 before inference.

The Play build sets `ORG_GRADLE_PROJECT_pleazyngPlayAiPacks=true`. This enables the AI pack modules and device-targeting config only for the Play AAB. Amazon, Fire TV, and sideload APK builds leave the flag off and continue using the existing immutable, SHA-256-verified model-data URLs when a compatible model is selected. The current manifest has no Samsung AOT model; Samsung LiteCore runtime libraries remain bundled with the app and are not fetched as remote payloads.

The packer stages only `.tflite` model data into the AI pack modules. Runtime code and native libraries remain in the app module. The generated pack inputs are copied under `android/ai_packs/*/src/main/assets` during the build and are gitignored.

## Size limits and practical effect

This moves optional NPU/Tensor model data out of the Play base install and onto on-demand delivery. The AAB still contains those model assets for Play to host, so this change does not remove the assets from the upload bundle. It reduces first-install/download size for devices that never request the accelerator models. Devices using a compatible NPU download the relevant pack once through Play; GPU/CPU fallback remains bundled and available.

Model-data totals from the current manifest are approximately 7.2 MiB for the generic NPU pack, 11.0 MiB for Tensor G5, and 27.2 MiB for Tensor G6 before Play compression. Google Play's device targeting is beta, and the Android provider probe remains the authority for whether the generic NPU pack is requested.

## Packaging regression

The signed Play build in [run 50905691024](https://github.com/snapetech-org/pleazyng/actions/runs/50905691024/job/157138087712) exposed a missing dependency. Android Gradle Plugin 9.3.1 reads the asset directories directly during pre-bundling. Neither AI module had a merge-assets task to trigger the copy. The app now requires both staging tasks before pre-bundling.

A clean isolated Gradle 9.9.3 release bundle using the production model packer, AI modules and targeting configuration executed all 54 tasks successfully. The bundle contained four generic models and two models for each Tensor group. The release job runs `python3 scripts/motion/verify_play_ai_packs.py pleazyng-android-play.aab` after signing to compare the file list, sizes and SHA-256 digests with staged data.

## Verification still required

Build the signed Play AAB with the workflow and inspect its modules/device-group assets. Then use Internal App Sharing or an internal test track on a Tensor G5 device, a Tensor G6 device, and a non-Tensor device to confirm that Play delivers the expected model variant and that the bundled GPU fallback still initializes when no pack is present. Also build the Amazon APKs with the flag unset and verify their pinned download behavior.
