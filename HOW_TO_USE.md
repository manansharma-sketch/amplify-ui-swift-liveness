# How to Use

How to add this fork's Fitpass face scan to your iOS app.

## Overview

This fork is AWS Amplify UI Face Liveness for SwiftUI (release 1.6.0) plus one new screen: `FitpassFaceLivenessDetectorView`. That screen is a Fitpass-branded layout around the standard Amazon Rekognition Face Liveness check, and it matches the Android `FitpassFaceLivenessDetector` from the `fitpass-liveness` branch of `amplify-ui-android`.

- **Repo:** [manansharma-sketch/amplify-ui-swift-liveness](https://github.com/manansharma-sketch/amplify-ui-swift-liveness), branch `fitpass-liveness`
- **Upstream:** [aws-amplify/amplify-ui-swift-liveness](https://github.com/aws-amplify/amplify-ui-swift-liveness), branch `main`
- **Swift package / product:** `AmplifyUILiveness` / `FaceLiveness`

What the fork changes:

| Area | Upstream `FaceLivenessDetectorView` | Fork `FitpassFaceLivenessDetectorView` |
| --- | --- | --- |
| Layout | Full-screen camera with AWS overlays | Your header, camera box, 120 pt status area, your footer |
| Start screen | AWS "Get ready" screen (optional) | Always skipped; show your own intro first |
| Oval | AWS face guide with grey outline | Own mask in `pageBackground`, 5 pt edge: red while scanning, green when verifying |
| Success | Reported as soon as AWS finishes | Edge turns green, oval shrinks (450 ms), then reported |
| Light challenge | Inside the camera view | Full screen, above the layout |
| REC dot, close button | Shown | Hidden by default |
| Camera permission denied | Alert asking to open Settings | Fails with `.cameraPermissionDenied` |
| Dependencies | `AWSPredictionsPlugin` (pulls in Comprehend, Polly, Rekognition, Textract, Transcribe, Translate clients) | Only `Amplify`, `AWSPluginsCore`, `AWSCognitoAuthPlugin`; the liveness client is built in (`FaceLivenessCore`) |

Unchanged: the oval size and position (sent by the server), timeouts, face-fit logic, the light challenge and the video upload. The original `FaceLivenessDetectorView` still ships and works as before, so you can use either view.

For a detailed list of what matches the Android version, see [FITPASS.md](FITPASS.md).

## Requirements

You need an iOS 15+ app built with Swift 5.7+ tools, plus an AWS account with Rekognition Face Liveness in a supported region.

| Item | Requirement |
| --- | --- |
| iOS deployment target | 15.0 or later |
| Swift tools | 5.7 or later (any recent Xcode) |
| Device | A real iPhone/iPad with a front camera; the Simulator has no camera |
| Amplify Swift | `amplify-swift` 2.60.2 or later (pulled in automatically) |
| AWS backend | A server endpoint that calls Rekognition `CreateFaceLivenessSession` and `GetFaceLivenessSessionResults` |
| Client credentials | Cognito (via Amplify Auth) or your own `AWSCredentialsProvider`, allowed to call `rekognition:StartFaceLivenessSession` |
| Info.plist | `NSCameraUsageDescription` |

**App size**: measured in a Release arm64 build, linked and with symbols stripped.

| Version | Installed | Download (gzip estimate) |
| --- | --- | --- |
| Upstream `amplify-ui-swift-liveness` | about 29 MB | about 9.3 MB |
| This fork | about 18 MB | about 6.4 MB |

The fork drops `AWSPredictionsPlugin` and the six AWS SDK service clients it brings in, which the liveness check never used. Most of the remaining size is Cognito (`AWSCognitoAuthPlugin`), which you already have if your app uses Amplify Auth. Exact numbers depend on your app; use Xcode's App Thinning Size Report for yours.

## Installation

Add the fork with Swift Package Manager, pinned to the `fitpass-liveness` branch. If your app already depends on the upstream `amplify-ui-swift-liveness`, remove it first: both packages define the `FaceLiveness` module and will clash.

**In Xcode**

1. File → Add Package Dependencies…
2. Paste `https://github.com/manansharma-sketch/amplify-ui-swift-liveness.git`
3. Dependency Rule: **Branch** → `fitpass-liveness` (or **Commit** → a specific commit to freeze it).
4. Add the `FaceLiveness` product to your app target.

**In a Package.swift**

```swift
dependencies: [
    .package(
        url: "https://github.com/manansharma-sketch/amplify-ui-swift-liveness.git",
        branch: "fitpass-liveness"
    )
],
targets: [
    .target(
        name: "MyApp",
        dependencies: [
            .product(name: "FaceLiveness", package: "amplify-ui-swift-liveness")
        ]
    )
]
```

**Local copy (for working on the fork)**: File → Add Package Dependencies… → Add Local… → pick the cloned folder.

**Info.plist**: add the camera prompt text, or the app crashes when the check opens the camera.

```xml
<key>NSCameraUsageDescription</key>
<string>We use the camera to check that you are a real person.</string>
```

## Backend setup

The backend is the same as for upstream Amplify Face Liveness; the fork changes nothing server side. Each check follows this flow:

1. Your app asks **your server** for a session; the server calls Rekognition `CreateFaceLivenessSession` and returns the `sessionId`.
2. The app shows `FitpassFaceLivenessDetectorView` with that `sessionId`. The view streams video to Rekognition using the app's AWS credentials.
3. On `.success`, the app asks your server for the result; the server calls `GetFaceLivenessSessionResults` and checks the confidence score.

Never decide pass/fail in the app: `.success` only means the video was sent, not that the person is live.

**Credentials, option A: Amplify Auth (Cognito).** Set up Amplify with a Cognito identity pool whose role (authenticated, or guest if allowed) may call `rekognition:StartFaceLivenessSession`. Add the generated `amplifyconfiguration.json` to your app, then configure Amplify once at launch:

```swift
import Amplify
import AWSCognitoAuthPlugin

@main
struct MyApp: App {
    init() {
        do {
            try Amplify.add(plugin: AWSCognitoAuthPlugin())
            try Amplify.configure()
        } catch {
            print("Amplify configure failed:", error)
        }
    }
    var body: some Scene { WindowGroup { ContentView() } }
}
```

**Credentials, option B: your own provider.** If your backend vends temporary AWS credentials, pass a type that conforms to `AWSCredentialsProvider` (from `AWSPluginsCore`) as `credentialsProvider:`; then Amplify Auth is not used for the check.

Minimum IAM policy for the client role:

```json
{
  "Version": "2012-10-17",
  "Statement": [{
    "Effect": "Allow",
    "Action": "rekognition:StartFaceLivenessSession",
    "Resource": "*"
  }]
}
```

The `region` you pass to the view must be the region the session was created in. See the [Amplify Face Liveness docs](https://ui.docs.amplify.aws/swift/connected-components/liveness) for a full backend walkthrough; the sample `HostApp` in this repo calls a REST API named `liveness` at `/liveness/create`.

## Usage

Show your own intro screen, fetch a `sessionId` from your server, then present `FitpassFaceLivenessDetectorView` full screen. The view sets `isPresented` to `false` itself when the check ends, and calls `onCompletion` exactly once.

```swift
import SwiftUI
import FaceLiveness

struct FaceScanEntryView: View {
    @State private var sessionID: String?
    @State private var isScanning = false

    var body: some View {
        // Your own intro screen: the AWS start screen is always skipped
        VStack(spacing: 16) {
            Text("Verify it's you").font(.title.bold())
            Button("Start face scan") {
                Task {
                    sessionID = try? await MyBackend.createLivenessSession()
                    isScanning = sessionID != nil
                }
            }
        }
        .fullScreenCover(isPresented: $isScanning) {
            if let sessionID {
                FitpassFaceLivenessDetectorView(
                    sessionID: sessionID,
                    region: "us-east-1",          // region the session was created in
                    isPresented: $isScanning,
                    onCompletion: { result in
                        switch result {
                        case .success:
                            // Video sent. Ask your server for the verdict.
                            Task { await MyBackend.fetchLivenessResult(sessionID) }
                        case .failure(let error):
                            print("Liveness failed:", error.message)
                        }
                    },
                    header: {
                        Text("Face scan").font(.title2.bold())
                    },
                    footer: {
                        Text("Good lighting • No glasses • Neutral face")
                            .font(.footnote)
                    }
                )
            }
        }
    }
}
```

`MyBackend` stands for your own networking code.

**Full initializer**

```swift
FitpassFaceLivenessDetectorView(
    sessionID: String,
    credentialsProvider: AWSCredentialsProvider? = nil,  // nil = Amplify Auth
    region: String,
    challengeOptions: ChallengeOptions = .init(),
    style: FitpassScanStyle = .init(),
    isPresented: Binding<Bool>,
    onCompletion: @escaping (Result<Void, FaceLivenessDetectionError>) -> Void,
    header: () -> Header,   // optional: omit both header and footer
    footer: () -> Footer
)
```

Without a header and footer, use the short form, which leaves both empty:

```swift
FitpassFaceLivenessDetectorView(
    sessionID: sessionID,
    region: "us-east-1",
    isPresented: $isScanning,
    onCompletion: handle
)
```

**Challenge type**: `challengeOptions` picks the camera for each challenge, e.g. `ChallengeOptions(faceMovementChallengeOption: .init(camera: .front))`. The server decides which challenge runs (`FaceMovementAndLightChallenge` or `FaceMovementChallenge`) based on the session you created.

**Upstream view**: `FaceLivenessDetectorView(sessionID:credentialsProvider:region:disableStartView:challengeOptions:isPresented:onCompletion:)` is still there for the stock AWS look.

## Customization

Style the scan screen with `FitpassScanStyle`; every field has a default that matches the Android Fitpass detector.

| Field | Type | Default | What it changes |
| --- | --- | --- | --- |
| `accent` | `Color` | `#D6453D` (red) | Spinner while connecting / starting the camera |
| `pageBackground` | `Color` | `.white` | Page background and the mask around the oval |
| `subtitle` | `String` | "Hold your head within the frame to complete the scan" | Status line when AWS has no message to show |
| `subtitleColor` | `Color` | `#6B6F76` (grey) | Status line colour |
| `ovalScanColor` | `Color` | `#D6453D` (red) | Oval edge while scanning |
| `ovalSuccessColor` | `Color` | `#1FAA59` (green) | Oval edge from "Verifying" through the success animation |
| `showRecordingIndicator` | `Bool` | `false` | Red REC dot on the camera |
| `showCancelButton` | `Bool` | `false` | Close button (top right); tapping it fails with `.userCancelled` |

```swift
let style = FitpassScanStyle(
    accent: .blue,
    pageBackground: Color(.systemBackground),
    subtitle: "Keep your face inside the oval",
    showCancelButton: true,
    ovalScanColor: .blue,
    ovalSuccessColor: .green
)

FitpassFaceLivenessDetectorView(
    sessionID: sessionID,
    region: "us-east-1",
    style: style,
    isPresented: $isScanning,
    onCompletion: handle
)
```

**Header and footer** are any SwiftUI views. They sit above and below the camera box, inside 24 pt side and 16 pt vertical padding. The camera box takes the remaining height, so a tall header or footer makes the oval smaller.

**Status text** comes from the library's strings. To change the wording or translate it, add the same keys to your app's `Localizable.strings`; your app's value wins:

| Key | Default |
| --- | --- |
| `amplify_ui_liveness_challenge_instruction_move_face_closer` | Move closer |
| `amplify_ui_liveness_challenge_instruction_move_face_back` | Move back |
| `amplify_ui_liveness_face_not_prepared_reason_no_face` | Move face in front of camera |
| `amplify_ui_liveness_challenge_instruction_multiple_faces_detected` | Only one face per check |
| `amplify_ui_liveness_challenge_instruction_hold_still` | Hold still (light challenge only) |
| `amplify_ui_liveness_challenge_verifying` | Verifying |

The full list is in `Sources/FaceLiveness/Resources/Base.lproj/Localizable.strings`.

**Fixed on purpose** (not configurable): oval size and position, timeouts, animation timings (oval move 450 ms, edge fade 250 ms, green hold before the shrink, shrink 450 ms) and the 120 pt status area.

## Handling results and errors

`onCompletion` gets `.success` once the video is sent and the success animation has played; get the liveness verdict from your server. Every failure is a `FaceLivenessDetectionError` with a `message` and a `recoverySuggestion`, compared with `==`.

```swift
onCompletion: { result in
    switch result {
    case .success:
        Task { await MyBackend.fetchLivenessResult(sessionID) }
    case .failure(let error):
        switch error {
        case .userCancelled:
            break                          // user closed the scan
        case .cameraPermissionDenied:
            showOpenSettingsPrompt()       // Fitpass view fails instead of showing an alert
        case .faceInOvalMatchExceededTimeLimitError, .sessionTimedOut,
             .countdownNoFace, .countdownFaceTooClose, .countdownMultipleFaces:
            offerRetry()                   // create a NEW session and try again
        default:
            showError(error.message)
        }
    }
}
```

| Error | When it happens | What to do |
| --- | --- | --- |
| `.userCancelled` | Close button tapped (`showCancelButton: true`) | Return to your intro screen |
| `.cameraPermissionDenied` | Camera access refused or restricted | Send the user to Settings |
| `.cameraNotAvailable` | No usable camera (e.g. Simulator) | Use a real device |
| `.faceInOvalMatchExceededTimeLimitError` | Face never fitted the oval in time | Retry with a new session |
| `.sessionTimedOut` | No final response from the server in time | Retry with a new session |
| `.countdownNoFace` / `.countdownFaceTooClose` / `.countdownMultipleFaces` | Face lost, too close, or more than one face | Retry with a new session |
| `.sessionInterrupted` | App went to background or a call came in | Retry with a new session |
| `.sessionNotFound` | Expired or wrong session ID | Create a new session |
| `.accessDenied` / `.invalidSignature` | Credentials can't call `StartFaceLivenessSession` | Fix the IAM role / Cognito setup |
| `.invalidRegion` | Region doesn't support Face Liveness | Pass the session's region |
| `.socketClosed` / `.throttling` / `.serviceUnavailable` / `.internalServer` / `.serviceQuotaExceeded` / `.validation` / `.unknown` | Network or service problem | Show `error.message`, retry later |

A session ID can be used only once. Always create a fresh one for each attempt.

## Troubleshooting and notes

| Symptom | Likely cause and fix |
| --- | --- |
| Crash when the scan opens | `NSCameraUsageDescription` missing from Info.plist |
| "Rotate your device" prompt | Device isn't portrait; iOS can't force orientation from a view. Lock your app or this screen to portrait |
| Build error: duplicate module `FaceLiveness` | Both the fork and upstream package are added; remove upstream |
| Spinner never goes away | Amplify not configured, no signed-in / guest credentials, or wrong `region` |
| `.accessDenied` right away | Cognito role lacks `rekognition:StartFaceLivenessSession` |
| Check fails on one device only | Turn on diagnostics (below) and compare the session's log lines |

**Diagnostics**: the detector logs one line per session event under the Amplify logging category `Liveness`. Enable it once at startup; see [DIAGNOSTICS.md](DIAGNOSTICS.md) for every field.

```swift
_ = Amplify.Logging.logger(forCategory: "Liveness", logLevel: .debug)
```

**During the check** the screen goes to full brightness and stays awake; both are restored afterwards.

**Platform differences from Android**: no `videoOptions` (iOS always records H.264), and portrait is requested by a prompt instead of being forced.

**Keeping the fork up to date**: all Fitpass code is in `Sources/FaceLiveness/Views/Fitpass/FitpassFaceLivenessDetectorView.swift`. Three AWS files have small changes, each marked with a `Fitpass` comment: `FaceLivenessDetectionView.swift`, `FaceLivenessDetectionViewModel.swift` and `LivenessViewController.swift`. To pull in a new AWS release:

```bash
git fetch origin
git checkout fitpass-liveness
git merge origin/main        # resolve conflicts around the "Fitpass" comments
git push fork fitpass-liveness
```

**Sample app**: `HostApp/HostApp.xcodeproj` shows Amplify setup, sign-in and session creation with the upstream view; swap in `FitpassFaceLivenessDetectorView` to try the Fitpass layout.

**License**: Apache-2.0, same as upstream; keep `LICENSE` and `NOTICE` when you redistribute.
