import Foundation
import DieselCairnModels

/// Operator worksheet only. Never contains executable commands, credentials or firmware.
public struct NavKalJob: Encodable, Sendable {
    public let format = "DieselCairn.NavKal.1"
    public let id = UUID()
    public let vin, engineSerial, ecmSerial, currentCalibration, requestedCalibration: String

    public enum Failure: Error, LocalizedError {
        case wrongProfile, incomplete, unchanged, mismatch
        public var errorDescription: String? {
            switch self {
            case .wrongProfile: "This worksheet covers the 2009 RE300 MaxxForce DT only."
            case .incomplete: "Enter the engine serial, ECM serial, current and requested calibration IDs."
            case .unchanged: "Enter a different target calibration for this update."
            case .mismatch: "The reported vehicle, controller or calibration does not match this job."
            }
        }
    }

    public init(profile: VehicleProfile, requested: String) throws {
        guard profile.year == "2009", profile.model == "RE300",
              profile.engine.caseInsensitiveCompare("MaxxForce DT") == .orderedSame else { throw Failure.wrongProfile }
        vin = try VINDecoder.validatedVIN(profile.vin)
        func field(_ input: String) throws -> String {
            let value = input.trimmingCharacters(in: .whitespaces)
            guard (1...96).contains(value.utf8.count),
                  value.utf8.allSatisfy({ (32...126).contains($0) }) else { throw Failure.incomplete }
            return value
        }
        engineSerial = try field(profile.engineSerial)
        ecmSerial = try field(profile.engineECMSerial)
        currentCalibration = try field(profile.engineCalibrationID)
        requestedCalibration = try field(requested)
        guard requestedCalibration.caseInsensitiveCompare(currentCalibration) != .orderedSame else { throw Failure.unchanged }
    }

    /// Checks a manually transcribed result. This cannot authenticate the source.
    public func checkReport(_ data: Data) throws {
        struct Report: Decodable {
            let format, vin, engineSerial, ecmSerial, currentCalibration, observedCalibration: String
            let id: UUID
            let faultScanRecorded: Bool
        }
        let report = try JSONDecoder().decode(Report.self, from: data)
        guard report.format == "DieselCairn.NavKal.OperatorReport.1", report.id == id,
              report.vin == vin, report.engineSerial == engineSerial, report.ecmSerial == ecmSerial,
              report.currentCalibration == currentCalibration, report.observedCalibration == requestedCalibration,
              report.faultScanRecorded else { throw Failure.mismatch }
    }
}
