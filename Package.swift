// swift-tools-version: 5.7
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "AmplifyUILiveness",
    defaultLocalization: "en",
    platforms: [.iOS(.v15)],
    products: [
        .library(
            name: "FaceLiveness",
            targets: ["FaceLiveness"]),
    ],
    dependencies: [
        .package(url: "https://github.com/aws-amplify/amplify-swift", from: "2.60.2")
    ],
    targets: [
        // Fitpass: the liveness streaming client, copied from amplify-swift's AWSPredictionsPlugin
        // so the AWS SDK service clients that plugin pulls in (about 23 MB) aren't linked.
        // See Sources/FaceLivenessCore/README.md.
        .target(
            name: "FaceLivenessCore",
            dependencies: [
                .product(name: "Amplify", package: "amplify-swift"),
                .product(name: "AWSPluginsCore", package: "amplify-swift")
            ],
            exclude: ["README.md"]
        ),
        .target(
            name: "FaceLiveness",
            dependencies: [
                "FaceLivenessCore",
                .product(name: "AWSPluginsCore", package: "amplify-swift"),
                .product(name: "AWSCognitoAuthPlugin", package: "amplify-swift")
            ],
            resources: [
                .process("Resources/Base.lproj"),
                .copy("Resources/face_detection_short_range.mlmodelc")
            ]
        ),
        .testTarget(
            name: "FaceLivenessTests",
            dependencies: ["FaceLiveness", "FaceLivenessCore"]),
    ]
)
