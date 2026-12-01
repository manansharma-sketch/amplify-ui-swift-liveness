# FaceLivenessCore

Fitpass fork: the Face Liveness streaming client (WebSocket session, event stream encoding,
SigV4 signing), copied from `AmplifyPlugins/Predictions/AWSPredictionsPlugin`
(`Liveness/`, `Streaming/`, `Signing/`) in aws-amplify/amplify-swift 2.63.0, commit
`62fa52b217a510ac3ff533b17bfc6e2517f3fc21`, Apache-2.0.

Changes (each marked "Fitpass fork"):
- `AWSPredictionsPlugin.startFaceLivenessSession` is now `FaceLivenessService.startFaceLivenessSession` (`Liveness/SPI/FaceLivenessService.swift`).
- `Liveness/SPI/AuthSession+LivenessCredentials.swift`: a copy of amplify-swift's `package`-only `resolveAWSCredentials()`.

Why: depending on `AWSPredictionsPlugin` pulled in six AWS SDK service clients that liveness
never uses, adding about 23 MB to apps. This code needs only `Amplify` and `AWSPluginsCore`.

To update it from a newer amplify-swift, copy those three folders again and reapply the rename.
