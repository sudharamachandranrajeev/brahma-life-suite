# sight_mlkit

Lets an app built on `brahma_core` read the text in pictures on Android, with
Google ML Kit. It is separate so that only apps that want it carry ML Kit.
Windows and Linux do not need it.

ML Kit reads on the phone; the picture and its text do not leave it. It does
tell Google that it was used (phone model, Android version, the app's name and
how the reading performed) and has no setting to stop that. So core asks the
user before the first read, and checks their answer before every one. They can
take it back on the sheet; an app's settings can offer the same with
`ref.read(sightConsentProvider).withdraw()`.

## Using it in an app

1. Add the package, from the same repository and version as `brahma_core`:

   ```yaml
   dependencies:
     sight_mlkit:
       git:
         url: https://github.com/sudharamachandranrajeev/brahma-life-suite.git
         path: sight_mlkit
   ```

2. Add its override at the root. In a suite, only the outermost app does this:

   ```dart
   ProviderScope(overrides: [mlKitSight, ...], child: ...)
   ```

3. Add these rules to the app's `android/app/proguard-rules.pro`, and name that
   file in `proguardFiles` of the release build. Without them the release build
   stops at `minifyReleaseWithR8`. A package without Android code of its own
   cannot bring the rules along.

   ```
   -dontwarn com.google.mlkit.vision.text.chinese.**
   -dontwarn com.google.mlkit.vision.text.devanagari.**
   -dontwarn com.google.mlkit.vision.text.japanese.**
   -dontwarn com.google.mlkit.vision.text.korean.**
   ```

Only Latin script is read.
