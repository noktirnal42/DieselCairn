import Foundation
import SwiftUI
import UniformTypeIdentifiers
import CryptoKit
import DieselCairnModels

public struct FlashProjectManifest: Codable {
    public let format: String
    public let formatVersion: Int
    public let projectID: UUID
    public let createdAt: Date
    public let vehicle: VehicleProfile
    public let module: String
    public let sourceFileName: String
    public let payloadByteCount: Int
    public let sha256: String
    public let payloadBase64: String
    public let executionProfile: String
    public let status: String
    public let notes: String
}

public struct FlashPackageDocument: FileDocument {
    public static var readableContentTypes: [UTType] { [.json] }
    public var data: Data

    public init(data: Data = Data()) { self.data = data }
    public init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
    public func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}

public struct CanTraceFixture: Codable {
    public let format: String
    public let version: Int
    public let source: String
    public let scenario: String
    public let frames: [J1939Frame]

    public init(scenario: String, frames: [J1939Frame]) {
        format = "DieselCairn CAN Trace"
        version = 1
        source = "SIMULATOR"
        self.scenario = scenario
        self.frames = frames
    }

    public func encoded() throws -> Data {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions.insert(.withFractionalSeconds)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var value = encoder.singleValueContainer()
            try value.encode(formatter.string(from: date))
        }
        return try encoder.encode(self)
    }

    public static func decode(_ data: Data) throws -> Self {
        let standardDates = ISO8601DateFormatter()
        let fractionalDates = ISO8601DateFormatter()
        fractionalDates.formatOptions.insert(.withFractionalSeconds)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let value = try decoder.singleValueContainer()
            if let seconds = try? value.decode(Double.self) {
                return Date(timeIntervalSinceReferenceDate: seconds)
            }
            let text = try value.decode(String.self)
            guard let date = fractionalDates.date(from: text) ?? standardDates.date(from: text) else {
                throw DecodingError.dataCorruptedError(in: value, debugDescription: "Invalid CAN trace timestamp.")
            }
            return date
        }
        return try decoder.decode(Self.self, from: data)
    }
}

public enum FlashPackageBuilderError: Error, Equatable, Hashable, Sendable, LocalizedError {
    case emptyPayload
    case payloadTooLarge

    public var errorDescription: String? {
        switch self {
        case .emptyPayload:
            "A flash project requires a non-empty source payload."
        case .payloadTooLarge:
            "A flash project payload must be 64 MiB or smaller."
        }
    }
}

public struct FlashProjectValidationResult: Equatable, Sendable {
    public let valid: Bool
    public let blockers: [String]

    public init(valid: Bool, blockers: [String]) {
        self.valid = valid
        self.blockers = blockers
    }
}

public enum FlashProjectValidator {
    public static let maximumPayloadByteCount = 64 * 1024 * 1024

    public static func isProjectOnlyStatus(_ status: String) -> Bool {
        status == "PROJECT_ONLY" || status.hasPrefix("PROJECT_ONLY — ")
    }

    public static func validate(_ project: FlashProjectManifest) -> FlashProjectValidationResult {
        var blockers: [String] = []
        if project.format != "DieselCairn Flash Project" {
            blockers.append("format must be 'DieselCairn Flash Project'.")
        }
        if project.formatVersion != 1 {
            blockers.append("formatVersion must be 1.")
        }
        guard let payload = Data(base64Encoded: project.payloadBase64), !payload.isEmpty else {
            blockers.append("payloadBase64 must decode to a non-empty payload.")
            return FlashProjectValidationResult(valid: false, blockers: blockers)
        }
        if payload.count > maximumPayloadByteCount {
            blockers.append("payload must be 64 MiB or smaller.")
        }
        if project.payloadByteCount != payload.count {
            blockers.append("payloadByteCount does not match the decoded payload.")
        }
        let digest = SHA256.hash(data: payload).map { String(format: "%02x", $0) }.joined()
        if project.sha256 != digest {
            blockers.append("sha256 does not match the decoded payload.")
        }
        if project.executionProfile != "UNASSIGNED" {
            blockers.append("executionProfile must be 'UNASSIGNED' for a project-only manifest.")
        }
        if !isProjectOnlyStatus(project.status) {
            blockers.append("status must identify a PROJECT_ONLY manifest.")
        }
        return FlashProjectValidationResult(valid: blockers.isEmpty, blockers: blockers)
    }
}

public enum FlashPackageBuilder {
    public static func build(vehicle: VehicleProfile, module: String, filename: String, payload: Data, notes: String) throws -> Data {
        guard !payload.isEmpty else { throw FlashPackageBuilderError.emptyPayload }
        guard payload.count <= FlashProjectValidator.maximumPayloadByteCount else {
            throw FlashPackageBuilderError.payloadTooLarge
        }
        let manifest = FlashProjectManifest(
            format: "DieselCairn Flash Project", formatVersion: 1, projectID: UUID(), createdAt: .now,
            vehicle: vehicle, module: module, sourceFileName: filename, payloadByteCount: payload.count,
            sha256: SHA256.hash(data: payload).map { String(format: "%02x", $0) }.joined(),
            payloadBase64: payload.base64EncodedString(), executionProfile: "UNASSIGNED",
            status: "PROJECT_ONLY — requires verified RE300 module identity, authorized calibration compatibility, and a validated transport profile",
            notes: notes
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(manifest)
    }
}
