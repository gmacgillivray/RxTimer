# Preparing RxTimer for distribution

Use a clean, full checkout of the intended main commit on a Mac with the iOS SDK and appropriate signing access. Run the shared WorkoutTimer suite and the relevant simulator walkthrough before distributing. Check the bundle identifier, version and build against App Store Connect.

## Local archive

Run `Scripts/release.sh` from the repository root. It prints a temporary output folder. Copy any archive you need to retain into durable storage. The script checks the app signature, bundle ID, version fields, supported device families, icon metadata, privacy manifest syntax and Core Data model. A successful archive can still be signed for development.

The product version comes from the app target's MARKETING_VERSION, currently 1.0. Keep the Debug and Release values aligned. Normal Xcode builds use CURRENT_PROJECT_VERSION. The script overrides that number with the first-parent commit count, which increases on a non-rewritten main branch. Rebuilding one commit repeats its build number. Branches can collide. For a resubmission, shallow checkout or a higher existing store number, choose an unused higher integer explicitly. Continue using overrides until the automatic count exceeds the last uploaded number.

```sh
RELEASE_VERSION=1.0 BUILD_NUMBER=123 Scripts/release.sh
```

## Local App Store export

Run `Scripts/release.sh export` with the same optional overrides. This builds an archive and requests a local IPA. It never uploads or requests provisioning updates. Xcode can contact Apple to check distribution settings. Keep keys and credentials outside this repository.

If export fails, check the signed-in Apple account, active Developer Program team and distribution permissions, registered identifier `com.foursummits.RxTimer`, distribution identity with its private key and matching App Store provisioning profile. A temporary personal development profile cannot substitute for distribution access. Retry export after addressing the reported signing error.

Before release, validate the selected archive with Organizer, verify privacy and store metadata, then test the processed build via TestFlight on iPhone and iPad. Record the exact commit, version, build, test results and unresolved device checks. Upload and submission are separate decisions.
