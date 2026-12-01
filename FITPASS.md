# Fitpass Face Liveness (iOS)

iOS port of `FitpassFaceLivenessDetector` from the `fitpass-liveness` branch of
`manansharma-sketch/amplify-ui-android`. Same layout, same colours, same animations, same
behaviour. AWS's check (oval, timeouts, face fit, light challenge) runs unchanged.

## Install

Xcode → File → Add Package Dependencies → Add Local… → pick this folder, then add the
`FaceLiveness` product to your app target (iOS 15+). Add `NSCameraUsageDescription` to your
app's Info.plist. Push this branch to your own GitHub repo to use it from a URL instead.

## Use

| Android (Compose)                         | iOS (SwiftUI)                                   |
|-------------------------------------------|-------------------------------------------------|
| `FitpassFaceLivenessDetector(...)`        | `FitpassFaceLivenessDetectorView(...)`          |
| `FitpassScanStyle(...)`                   | `FitpassScanStyle(...)` (same fields/defaults)  |
| `onComplete` / `onError`                  | `onCompletion: (Result<Void, FaceLivenessDetectionError>)` |
| `header = { ... }` / `footer = { ... }`   | `header: { ... }` / `footer: { ... }`           |

```swift
import FaceLiveness

FitpassFaceLivenessDetectorView(
    sessionID: sessionID,
    region: "us-east-1",
    style: FitpassScanStyle(),          // optional, defaults match Android
    isPresented: $isScanning,
    onCompletion: { result in
        switch result {
        case .success:
            // check finished, fetch the result from your backend
        case .failure(let error):
            // .userCancelled, .sessionTimedOut, .cameraPermissionDenied, ...
        }
    },
    header: {
        Text("Face scan").font(.title2.bold())
    },
    footer: {
        Text("Good lighting • No glasses • Neutral face")
    }
)
```

## What matches Android

- Header / camera box / 120pt status area / footer; 24pt side and 16pt vertical padding.
- AWS start view always skipped: show your own intro screen first.
- Placeholder oval (120,126,360,514 on the 480x640 video) that animates (450ms) to the server's oval.
- Own oval mask in `pageBackground`, without AWS's grey outline.
- 5pt edge: `ovalScanColor` while scanning, fades (250ms) to `ovalSuccessColor` exactly when "Verifying" shows.
- After AWS finishes: green for 650ms, then the oval and edge shrink to the centre (450ms), then success is reported.
- One grey 16pt status line with AWS's wording ("Move closer", "Move back", "Move face in front of camera",
  "Only one face per check", "Hold still" (light challenge only), "Verifying"), falling back to `subtitle`.
- Light challenge colours drawn full screen, above the layout.
- REC indicator and close button hidden by default (`showRecordingIndicator`, `showCancelButton`).
- Spinner in `accent` while connecting / starting the camera.
- Camera permission denied → fails with `.cameraPermissionDenied` (iOS also asks for permission first
  if it hasn't been asked yet).
- Max brightness and screen kept awake during the check.

## Differences that come from the platform

- No `videoOptions` / codec choice: iOS always records H.264 with Apple's encoder.
- Portrait: iOS can't force the orientation from a view, so (like AWS's iOS view) a "rotate your
  device" prompt is shown if the device isn't portrait.

## AWS files touched

Kept as small as possible, each change marked `Fitpass` so AWS updates merge easily:

- `Views/Fitpass/FitpassFaceLivenessDetectorView.swift` (new, everything Fitpass)
- `Views/Liveness/FaceLivenessDetectionView.swift`: shows the Fitpass layout in Fitpass mode
- `Views/Liveness/FaceLivenessDetectionViewModel.swift`: two switches
- `Views/Liveness/LivenessViewController.swift`: honours those switches

## Smaller dependencies

The liveness streaming client (`Liveness/`, `Streaming/`, `Signing/` from amplify-swift 2.63.0's
`AWSPredictionsPlugin`) is copied into `Sources/FaceLivenessCore`, so the package no longer depends
on `AWSPredictionsPlugin` and the AWS SDK service clients it pulls in. That cuts about 10 MB from
apps (Release arm64: 28.7 MB → 18.1 MB). See `Sources/FaceLivenessCore/README.md`.
