
import Foundation
import SwiftUI

enum AppTab: String, CaseIterable {
    case dashboard = "Dash"
    case quick = "Quick"
    case tuning = "Tuning"
    case diagnostics = "Diag"
    case settings = "Settings"

    var icon: String {
        switch self {
        case .dashboard: return "gauge.with.dots.needle.bottom.50percent"
        case .quick: return "bolt.circle.fill"
        case .tuning: return "slider.horizontal.3"
        case .diagnostics: return "waveform.path.ecg.rectangle"
        case .settings: return "gearshape.fill"
        }
    }
}

enum SpeedUnit: String, CaseIterable, Identifiable {
    case kmh = "KM/H"
    case mph = "MPH"
    var id: String { rawValue }
}

final class AppSettings: ObservableObject {
    @AppStorage("speedUnit") var speedUnitRaw: String = SpeedUnit.kmh.rawValue
    @AppStorage("demoMode") var demoMode: Bool = true
    @AppStorage("startupAnimation") var startupAnimation: Bool = true
    @AppStorage("tuningUnlocked") var tuningUnlocked: Bool = false
    @AppStorage("showRawPackets") var showRawPackets: Bool = true

    var speedUnit: SpeedUnit {
        get { SpeedUnit(rawValue: speedUnitRaw) ?? .kmh }
        set { speedUnitRaw = newValue.rawValue }
    }
}

struct Telemetry: Equatable {
    var speedKmh: Double = 0
    var rpm: Int = 0
    var odometerKm: Double = 0
    var voltage: Double = 0
    var dcCurrent: Double = 0
    var phaseCurrent: Double = 0
    var phaseVoltage: Double = 0
    var torque: Double = 0
    var motorAngle: Int = 0
    var zeroAngle: Int = 0
    var motorTemp: Double = 0
    var controllerTemp: Double = 0
    var warningCode: Int = 0
    var errorCode: Int = 0
    var soc: Double = 0
    var rawHex: String = ""
    var packetCount: Int = 0
    var characteristic: String = "FFE1"

    static let demo = Telemetry(
        speedKmh: 68.4,
        rpm: 1615,
        odometerKm: 742.6,
        voltage: 73,
        dcCurrent: 16.50,
        phaseCurrent: 53.01,
        phaseVoltage: 28.86,
        torque: 6.81,
        motorAngle: 2768,
        zeroAngle: 2330,
        motorTemp: 23.36,
        controllerTemp: 15.37,
        warningCode: 0,
        errorCode: 0,
        soc: 72,
        rawHex: "AA 55 35 01 44 14 32 1E 48 26 2A 22 2A 00 05 00 3A 1D 00",
        packetCount: 128,
        characteristic: "FFE1"
    )
}

enum ParamKind {
    case toggle
    case number
}

struct TuningParameter: Identifiable, Equatable {
    let id: Int
    let backendName: String
    let displayName: String
    let detail: String
    let kind: ParamKind
    let range: ClosedRange<Double>
    let critical: Bool
    var originalValue: Double?
    var currentValue: Double?
}
