// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "PrayerTimes",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "PrayerTimes", targets: ["PrayerTimesApp"]),
        .library(name: "PrayerCore", targets: ["PrayerCore"]),
    ],
    dependencies: [
        .package(url: "https://github.com/batoulapps/adhan-swift", exact: "1.5.0"),
    ],
    targets: [
        // Platform-independent prayer logic (reusable for a future iOS app).
        .target(
            name: "PrayerCore",
            dependencies: [.product(name: "Adhan", package: "adhan-swift")]
        ),
        // macOS menu bar app.
        .executableTarget(
            name: "PrayerTimesApp",
            dependencies: ["PrayerCore"]
        ),
        // XCTest is not available with Command Line Tools only,
        // so checks run as a plain executable: `swift run PrayerCoreChecks`.
        .executableTarget(
            name: "PrayerCoreChecks",
            dependencies: ["PrayerCore"]
        ),
    ]
)
