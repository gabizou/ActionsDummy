# Release flow demo

A stand-in for Sponge's api-N branches, used to try the recommended-release workflow.

- `gradle.properties`: `recommendedVersion` is what a release flips.
- `SpongeAPI/gradle.properties`: the API version, part of the tag name.
- `.github/workflows/deploy.yaml`: a stand-in build that only computes the version and waits.
- `.github/workflows/release.yaml`: the release workflow under test.
- `scripts/release-notes.sh`: builds the release notes.
