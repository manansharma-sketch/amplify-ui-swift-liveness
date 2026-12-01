//
// Fitpass addition to the amplify-ui-swift-liveness FaceLiveness module (Apache-2.0).
//
// iOS port of FitpassFaceLivenessDetector.kt from the fitpass-liveness branch of
// manansharma-sketch/amplify-ui-android. Adds the same Fitpass-branded layout around the
// standard Face Liveness challenge.
//
// Unchanged on purpose: oval size and position (sent by the server), timeouts, face-fit
// logic, and the light challenge. All of that still runs in AWS's own code.
//
// AWS files touched (kept as small as possible, each marked "Fitpass"):
//  - FaceLivenessDetectionView.swift: renders this layout instead of AWS's in Fitpass mode.
//  - FaceLivenessDetectionViewModel.swift: two switches (skip AWS's oval, external light view).
//  - LivenessViewController.swift: honours those two switches.
//

import SwiftUI
import UIKit
@_spi(PredictionsFaceLiveness) import AWSPredictionsPlugin

// MARK: - Public API

/// Visual settings for the Fitpass scan screen.
public struct FitpassScanStyle {
    public var accent: Color
    public var pageBackground: Color
    public var subtitle: String
    public var subtitleColor: Color
    public var showRecordingIndicator: Bool
    public var showCancelButton: Bool
    /// Oval edge colour while scanning.
    public var ovalScanColor: Color
    /// Oval edge colour once AWS has finished the check.
    public var ovalSuccessColor: Color

    public init(
        accent: Color = Color(red: 214 / 255, green: 69 / 255, blue: 61 / 255), // #D6453D
        pageBackground: Color = .white,
        subtitle: String = "Hold your head within the frame to complete the scan",
        subtitleColor: Color = Color(red: 107 / 255, green: 111 / 255, blue: 118 / 255), // #6B6F76
        showRecordingIndicator: Bool = false,
        showCancelButton: Bool = false,
        ovalScanColor: Color = Color(red: 214 / 255, green: 69 / 255, blue: 61 / 255), // #D6453D
        ovalSuccessColor: Color = Color(red: 31 / 255, green: 170 / 255, blue: 89 / 255) // #1FAA59
    ) {
        self.accent = accent
        self.pageBackground = pageBackground
        self.subtitle = subtitle
        self.subtitleColor = subtitleColor
        self.showRecordingIndicator = showRecordingIndicator
        self.showCancelButton = showCancelButton
        self.ovalScanColor = ovalScanColor
        self.ovalSuccessColor = ovalSuccessColor
    }
}

/// Same behaviour as ``FaceLivenessDetectorView``, with a Fitpass layout:
/// header, camera with the AWS oval, status text, footer.
///
/// The AWS start view is always skipped. Show your own intro screen before this.
///
/// ```swift
/// FitpassFaceLivenessDetectorView(
///     sessionID: sessionID,
///     region: "us-east-1",
///     isPresented: $isPresented,
///     onCompletion: { result in ... },
///     header: { Text("Face scan").font(.title2.bold()) },
///     footer: { TipsView() }
/// )
/// ```
public struct FitpassFaceLivenessDetectorView<Header: View, Footer: View>: View {
    private let detector: FaceLivenessDetectorView

    public init(
        sessionID: String,
        credentialsProvider: AWSCredentialsProvider? = nil,
        region: String,
        challengeOptions: ChallengeOptions = .init(),
        style: FitpassScanStyle = .init(),
        isPresented: Binding<Bool>,
        onCompletion: @escaping (Result<Void, FaceLivenessDetectionError>) -> Void,
        @ViewBuilder header: () -> Header,
        @ViewBuilder footer: () -> Footer
    ) {
        var detector = FaceLivenessDetectorView(
            sessionID: sessionID,
            credentialsProvider: credentialsProvider,
            region: region,
            disableStartView: true, // Fitpass shows its own intro screen
            challengeOptions: challengeOptions,
            isPresented: isPresented,
            onCompletion: onCompletion
        )
        detector.fitpass = FitpassConfiguration(
            style: style,
            header: AnyView(header()),
            footer: AnyView(footer())
        )
        // Also hides the close button on the rotate-device prompt, as on the scan screen.
        detector.cancelButtonOptions.isHidden = !style.showCancelButton
        self.detector = detector
    }

    public var body: some View {
        detector
    }
}

extension FitpassFaceLivenessDetectorView where Header == EmptyView, Footer == EmptyView {
    public init(
        sessionID: String,
        credentialsProvider: AWSCredentialsProvider? = nil,
        region: String,
        challengeOptions: ChallengeOptions = .init(),
        style: FitpassScanStyle = .init(),
        isPresented: Binding<Bool>,
        onCompletion: @escaping (Result<Void, FaceLivenessDetectionError>) -> Void
    ) {
        self.init(
            sessionID: sessionID,
            credentialsProvider: credentialsProvider,
            region: region,
            challengeOptions: challengeOptions,
            style: style,
            isPresented: isPresented,
            onCompletion: onCompletion,
            header: { EmptyView() },
            footer: { EmptyView() }
        )
    }
}

// MARK: - Internal configuration

/// What ``FaceLivenessDetectorView`` needs to render the Fitpass layout.
struct FitpassConfiguration {
    let style: FitpassScanStyle
    let header: AnyView
    let footer: AnyView
}

// MARK: - Layout

private let statusAreaHeight: CGFloat = 120

/// Size of the grey AWS message line above the tips.
private let instructionTextSize: CGFloat = 16

/// AWS's own placeholder oval for the 480x640 preview (same values as AWS's Android start view:
/// RectF(120, 126, 360, 514)).
private let placeholderOval = CGRect(x: 120, y: 126, width: 240, height: 388)

/// Width of the camera video the server's oval is given in.
private let videoWidth: CGFloat = 480

private let ovalAnimationSeconds: Double = 0.45

/// Width of the oval edge, and how fast its colour changes.
private let ringWidth: CGFloat = 5
private let ringFadeSeconds: Double = 0.25

/// How long the edge stays fully green before the oval starts shrinking.
private let greenHoldSeconds: Double = 0.4

/// Compose's FastOutSlowInEasing, cubic-bezier(0.4, 0, 0.2, 1).
private func fastOutSlowIn(_ duration: Double) -> Animation {
    .timingCurve(0.4, 0, 0.2, 1, duration: duration)
}

/// Steps of the success sequence after AWS finishes the check.
private enum SuccessPhase { case none, green, shrink }

/// The Fitpass scan screen. Shown for every display state of ``FaceLivenessDetectorView`` in
/// Fitpass mode; the camera only once the check is running (`showsCamera`).
struct FitpassScanLayout: View {
    let configuration: FitpassConfiguration
    @ObservedObject var viewModel: FaceLivenessDetectionViewModel
    let showsCamera: Bool
    /// Reports success to the app, once the green edge and the shrink have played.
    let onSuccessSequenceFinished: () -> Void

    // Success sequence, started only after AWS's code has finished the check
    // (video sent, session closed): edge turns green, then the oval shrinks,
    // then we report completion to the app.
    @State private var successPhase: SuccessPhase = .none

    /// The last oval AWS sent, so we know where to shrink to.
    @State private var lastServerOval: CGRect?

    private var style: FitpassScanStyle { configuration.style }
    private var state: LivenessStateMachine.State { viewModel.livenessState.state }

    var body: some View {
        ZStack {
            style.pageBackground.edgesIgnoringSafeArea(.all)

            VStack(spacing: 0) {
                configuration.header

                // Camera area. The preview is fitted into this box, so the AWS oval is scaled to
                // fit here. Its position relative to the video is unchanged.
                cameraArea
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                Spacer().frame(height: 16)

                // Status: one grey line just above the tips. It shows AWS's message
                // ("Move closer", "Hold still"...) and falls back to the Fitpass subtitle.
                // Fixed height: if this area grew or shrank, the camera box above would
                // resize and the oval would visibly change size.
                VStack {
                    Spacer(minLength: 0)
                    Text(awsMessage ?? style.subtitle)
                        .font(.system(size: instructionTextSize))
                        .foregroundColor(style.subtitleColor)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .frame(height: statusAreaHeight)

                Spacer().frame(height: 16)

                configuration.footer
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 16)

            // Light challenge stays full-screen so enough light reaches the face
            if showsCamera, let freshnessView = viewModel.externalFreshnessView {
                FitpassFreshnessHost(view: freshnessView)
                    .edgesIgnoringSafeArea(.all)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }

            if style.showCancelButton {
                VStack {
                    HStack {
                        Spacer()
                        CancelButton(options: .init(), action: viewModel.closeButtonAction)
                    }
                    .padding(16)
                    Spacer()
                }
            }
        }
        .onChange(of: serverOval) { oval in
            if let oval { lastServerOval = oval }
        }
        .onChange(of: state == .completed) { completed in
            guard completed, successPhase == .none else { return }
            startSuccessSequence()
        }
    }

    // MARK: Camera, oval and edge

    private var cameraArea: some View {
        GeometryReader { geometry in
            let previewRect = LivenessPreviewGeometry.previewRect(fittingIn: geometry.size)
            let shrinking = successPhase == .shrink && lastServerOval != nil

            ZStack(alignment: .topLeading) {
                if showsCamera {
                    CameraView(faceLivenessDetectionViewModel: viewModel)
                }

                // Step 1 (initial face): AWS has not sent the oval yet, so we draw AWS's own
                // placeholder oval. Step 2: the real oval from the server. The drawn oval
                // animates between them; the check itself always uses the server's oval, so this
                // animation is visual only.
                //
                // Our own mask, without AWS's grey outline, so the coloured edge is the only
                // outline.
                FitpassOvalMask(videoOval: targetOval, previewRect: previewRect)
                    .fill(style.pageBackground, style: FillStyle(eoFill: true))
                    .animation(fastOutSlowIn(ovalAnimationSeconds), value: targetOval)

                // Oval edge: red while scanning, green exactly when AWS shows "Verifying"
                // (capture done, not the result) and through the success sequence. While
                // shrinking, the edge thins out with the oval and reaches zero together.
                FitpassOvalRing(
                    videoOval: targetOval,
                    previewRect: previewRect,
                    lineWidth: ringWidth,
                    shrinkReferenceWidth: shrinking ? lastServerOval?.width : nil
                )
                .fill(isVerifying ? style.ovalSuccessColor : style.ovalScanColor)
                .animation(fastOutSlowIn(ringFadeSeconds), value: isVerifying)
                .animation(fastOutSlowIn(ovalAnimationSeconds), value: targetOval)

                if style.showRecordingIndicator && serverOval != nil {
                    RecordingButton()
                        .accessibilityHidden(true)
                        .padding(8)
                        .offset(x: previewRect.minX, y: previewRect.minY)
                }

                if isLoadingCamera {
                    // `.tint(_:)` doesn't color the circular style on iOS 15
                    ProgressView()
                        .progressViewStyle(CircularProgressViewStyle(tint: style.accent))
                        .frame(width: geometry.size.width, height: geometry.size.height)
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .clipped()
        }
    }

    /// The oval currently sent by the server, in 480x640 video coordinates, while AWS has it
    /// on screen.
    private var serverOval: CGRect? {
        guard viewModel.livenessState.isFaceGuideDisplayed,
              let box = viewModel.sessionConfiguration?.ovalMatchChallenge.oval.boundingBox
        else { return nil }
        return CGRect(x: box.x, y: box.y, width: box.width, height: box.height)
    }

    /// Where the drawn oval is heading, in 480x640 video coordinates.
    private var targetOval: CGRect {
        if successPhase == .shrink, let finalOval = lastServerOval {
            // Last step: shrink to a point at the oval's centre, only after the check
            // finished and the edge has turned green.
            return CGRect(x: finalOval.midX, y: finalOval.midY, width: 0, height: 0)
        }
        if let serverOval { return serverOval }
        // AWS cleared the oval while finishing: hold it where it was.
        if let lastServerOval { return lastServerOval }
        return placeholderOval
    }

    private var isVerifying: Bool {
        switch state {
        case .completedDisplayingFreshness, .completedNoLightCheck, .completed:
            return true
        default:
            return successPhase != .none
        }
    }

    private var isLoadingCamera: Bool {
        !showsCamera || state == .initial
    }

    private func startSuccessSequence() {
        successPhase = .green
        DispatchQueue.main.asyncAfter(deadline: .now() + ringFadeSeconds + greenHoldSeconds) {
            successPhase = .shrink
            DispatchQueue.main.asyncAfter(deadline: .now() + ovalAnimationSeconds) {
                onSuccessSequenceFinished()
            }
        }
    }

    // MARK: Status text

    private var isLightChallenge: Bool {
        if case .faceMovementAndLightChallenge = viewModel.challengeReceived { return true }
        return false
    }

    /// AWS's own message for the current state, with the same wording as Android. `nil` shows
    /// the Fitpass subtitle instead.
    private var awsMessage: String? {
        switch state {
        case .pendingFacePreparedConfirmation(let reason),
             .awaitingFaceInOvalMatch(let reason, _):
            return message(for: reason)
        case .recording(ovalDisplayed: true):
            return LocalizedStrings.challenge_instruction_move_face_closer
        case .faceMatched, .displayingFreshness:
            // Same rule as Android: "Hold still" is not shown for the no-light challenge.
            return isLightChallenge ? LocalizedStrings.challenge_instruction_hold_still : nil
        case .completedDisplayingFreshness, .completedNoLightCheck, .completed:
            return LocalizedStrings.challenge_verifying
        default:
            return nil
        }
    }

    private func message(for reason: LivenessStateMachine.FaceNotPreparedReason) -> String? {
        switch reason {
        case .pendingCheck:
            return nil
        case .faceTooClose:
            return LocalizedStrings.challenge_instruction_move_face_back
        case .moveFaceCloser, .noFace, .multipleFaces:
            return reason.localizedValue
        }
    }
}

// MARK: - Drawing

/// Same as AWS's face guide, minus the grey oval outline: fills the area with the background
/// colour and cuts the oval out, so the camera shows only inside the oval. Drawing only; AWS's
/// check is unaffected. Fill it with `eoFill`.
private struct FitpassOvalMask: Shape {
    var videoOval: CGRect
    let previewRect: CGRect

    var animatableData: AnimatableRect {
        get { AnimatableRect(videoOval) }
        set { videoOval = newValue.rect }
    }

    func path(in rect: CGRect) -> Path {
        var path = Path(rect)
        let oval = mapToView(videoOval, previewRect: previewRect)
        if oval.width > 0, oval.height > 0 {
            path.addEllipse(in: oval)
        }
        return path
    }
}

/// Oval edge drawn exactly on the oval.
private struct FitpassOvalRing: Shape {
    var videoOval: CGRect
    let previewRect: CGRect
    let lineWidth: CGFloat
    /// While shrinking: the width the oval shrinks from, so the edge thins in proportion.
    let shrinkReferenceWidth: CGFloat?

    var animatableData: AnimatableRect {
        get { AnimatableRect(videoOval) }
        set { videoOval = newValue.rect }
    }

    func path(in rect: CGRect) -> Path {
        let oval = mapToView(videoOval, previewRect: previewRect)
        var scale: CGFloat = 1
        if let reference = shrinkReferenceWidth, reference > 0 {
            scale = min(max(videoOval.width / reference, 0), 1)
        }
        guard scale > 0.01, oval.width > 0 else { return Path() }
        return Path(ellipseIn: oval).strokedPath(StrokeStyle(lineWidth: lineWidth * scale))
    }
}

/// Scales a rect in 480x640 video coordinates onto the fitted preview, in the camera box's
/// coordinates.
private func mapToView(_ videoRect: CGRect, previewRect: CGRect) -> CGRect {
    let scaled = LivenessPreviewGeometry.ovalRect(
        forVideoOval: videoRect,
        videoSize: CGSize(width: videoWidth, height: videoWidth * 4 / 3),
        previewWidth: previewRect.width
    )
    return scaled.offsetBy(dx: previewRect.minX, dy: previewRect.minY)
}

/// A `CGRect` SwiftUI can animate.
private struct AnimatableRect: VectorArithmetic {
    var origin: AnimatablePair<CGFloat, CGFloat>
    var size: AnimatablePair<CGFloat, CGFloat>

    init(_ rect: CGRect) {
        origin = AnimatablePair(rect.minX, rect.minY)
        size = AnimatablePair(rect.width, rect.height)
    }

    private init(origin: AnimatablePair<CGFloat, CGFloat>, size: AnimatablePair<CGFloat, CGFloat>) {
        self.origin = origin
        self.size = size
    }

    var rect: CGRect {
        CGRect(x: origin.first, y: origin.second, width: size.first, height: size.second)
    }

    static var zero: AnimatableRect { AnimatableRect(.zero) }

    static func + (lhs: AnimatableRect, rhs: AnimatableRect) -> AnimatableRect {
        AnimatableRect(origin: lhs.origin + rhs.origin, size: lhs.size + rhs.size)
    }

    static func - (lhs: AnimatableRect, rhs: AnimatableRect) -> AnimatableRect {
        AnimatableRect(origin: lhs.origin - rhs.origin, size: lhs.size - rhs.size)
    }

    mutating func scale(by rhs: Double) {
        origin.scale(by: rhs)
        size.scale(by: rhs)
    }

    var magnitudeSquared: Double {
        origin.magnitudeSquared + size.magnitudeSquared
    }
}

/// Hosts AWS's light-challenge view full screen, above the Fitpass layout. AWS's view
/// controller drives its colours exactly as it does its own.
private struct FitpassFreshnessHost: UIViewRepresentable {
    let view: FreshnessView

    func makeUIView(context: Context) -> FreshnessView {
        view.clearColors()
        return view
    }

    func updateUIView(_ uiView: FreshnessView, context: Context) {}
}
