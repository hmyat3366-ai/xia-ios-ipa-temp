import XCTest
@testable import XiaMusic

final class PerformanceModeTests: XCTestCase {
    func testIPhone7HardwareResolvesToLowInAuto() {
        let iphone7 = PerformanceSignals(
            osVersion: "15.8",
            machineIdentifier: "iPhone9,1",
            physicalMemoryMB: 2048,
            processorCount: 4,
            maxScreenFPS: 60,
            thermalState: .nominal,
            isLowPowerMode: false,
            batteryLevel: 0.85,
            isCharging: false,
            isMemoryConstrained: false,
            recentFrameDropRatio: 0.0
        )
        XCTAssertEqual(DevicePerformanceDetector.detectAutoTier(signals: iphone7), .low)

        let profile = DevicePerformanceDetector.buildProfile(preference: .auto, signals: iphone7)
        XCTAssertEqual(profile.effectiveTier, .low)
        XCTAssertEqual(profile.liquidGlassQuality, .lightweight)
        XCTAssertFalse(profile.enableMeshBackdrop)
        XCTAssertFalse(profile.enableSkeletonPulse)
        XCTAssertFalse(profile.enableLyricsBlur)
        XCTAssertEqual(profile.maxAnalysisThreads, 1)
        XCTAssertEqual(profile.maxArtworkDecodePixels, 480)
        XCTAssertFalse(profile.allowProMotionBoost)
    }

    func testManualModeOverridesHardwareDetectionImmediately() {
        let iphone7 = PerformanceSignals(
            osVersion: "15.8",
            machineIdentifier: "iPhone9,1",
            physicalMemoryMB: 2048,
            processorCount: 4,
            maxScreenFPS: 60,
            thermalState: .nominal,
            isLowPowerMode: false,
            batteryLevel: 0.90,
            isCharging: true,
            isMemoryConstrained: false,
            recentFrameDropRatio: 0.0
        )

        let balanced = DevicePerformanceDetector.buildProfile(preference: .balanced, signals: iphone7)
        XCTAssertEqual(balanced.effectiveTier, .balanced)
        XCTAssertEqual(balanced.liquidGlassQuality, .balanced)
        XCTAssertTrue(balanced.enableMeshBackdrop)

        let high = DevicePerformanceDetector.buildProfile(preference: .high, signals: iphone7)
        XCTAssertEqual(high.effectiveTier, .high)
        XCTAssertEqual(high.liquidGlassQuality, .full)
        XCTAssertTrue(high.enableMeshDrift)
        // Even in HIGH mode, 60 Hz hardware never activates ProMotion boost
        XCTAssertFalse(high.allowProMotionBoost)
    }

    func testProMotionDeviceAllowsBoostOnlyInHighAndNominalThermal() {
        let pro = PerformanceSignals(
            osVersion: "18.2",
            machineIdentifier: "iPhone17,1",
            physicalMemoryMB: 8192,
            processorCount: 6,
            maxScreenFPS: 120,
            thermalState: .nominal,
            isLowPowerMode: false,
            batteryLevel: 0.80,
            isCharging: false,
            isMemoryConstrained: false,
            recentFrameDropRatio: 0.0
        )

        let high = DevicePerformanceDetector.buildProfile(preference: .high, signals: pro)
        XCTAssertTrue(high.allowProMotionBoost)

        var hotPro = pro
        hotPro.thermalState = .serious
        XCTAssertEqual(DevicePerformanceDetector.detectAutoTier(signals: hotPro), .low)
        let hotHigh = DevicePerformanceDetector.buildProfile(preference: .high, signals: hotPro)
        XCTAssertFalse(hotHigh.allowProMotionBoost)
    }
}
