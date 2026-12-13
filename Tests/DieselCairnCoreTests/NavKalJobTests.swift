import XCTest
import DieselCairnCore
import DieselCairnModels

final class NavKalJobTests: XCTestCase {
    private var vehicle: VehicleProfile {
        var p = VehicleProfile()
        p.vin = "1M8GDM9AXKP042788"
        p.engineSerial = "engine"
        p.engineECMSerial = "ecm"
        p.engineCalibrationID = "old"
        p.notes = "private note"
        return p
    }

    func testInvalidWorksheet() throws {
        for field in [\VehicleProfile.engineSerial, \.engineECMSerial, \.engineCalibrationID, \.vin, \.engine, \.year, \.model] {
            var p = vehicle
            p[keyPath: field] = " "
            XCTAssertThrowsError(try NavKalJob(profile: p, requested: "new"))
        }
        for input in ["OLD", " ", "bad\ntext"] {
            XCTAssertThrowsError(try NavKalJob(profile: vehicle, requested: input))
        }
    }

    func testReportBindingAndMinimalExport() throws {
        let job = try NavKalJob(profile: vehicle, requested: "new")
        let data = try JSONEncoder().encode(job)
        var report = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(Set(report.keys), ["format", "id", "vin", "engineSerial", "ecmSerial", "currentCalibration", "requestedCalibration"])
        XCTAssertThrowsError(try job.checkReport(data))
        report["format"] = "DieselCairn.NavKal.OperatorReport.1"
        report["observedCalibration"] = report.removeValue(forKey: "requestedCalibration")
        report["faultScanRecorded"] = true
        try job.checkReport(JSONSerialization.data(withJSONObject: report))
        for key in report.keys {
            var changed = report
            changed[key] = "mismatch"
            XCTAssertThrowsError(try job.checkReport(JSONSerialization.data(withJSONObject: changed)))
        }
    }
}

#if os(macOS)
extension NavKalJobTests {
    func testPowerShellRoundTrip() throws {
        guard let path = ProcessInfo.processInfo.environment["DIESELCAIRN_PWSH"] else {
            throw XCTSkip("Set DIESELCAIRN_PWSH to the absolute path of pwsh for the integration test.")
        }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let job = try NavKalJob(profile: vehicle, requested: "new")
        let file = dir.appendingPathComponent("job.json")
        try JSONEncoder().encode(job).write(to: file)
        let script = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("scripts/NavKalWorksheet.ps1")
        func run(_ input: String) throws -> Int32 {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: path)
            process.arguments = ["-NoProfile", "-File", script.path, "-Worksheet", file.path]
            let pipe = Pipe()
            process.standardInput = pipe
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            try process.run()
            pipe.fileHandleForWriting.write(Data(input.utf8))
            pipe.fileHandleForWriting.closeFile()
            process.waitUntilExit()
            return process.terminationStatus
        }
        let identity = "\(job.vin)\nengine\necm\n"
        let answers = identity + "old\nnew\nCOMPLETE\n" + identity + "new\nRECORDED\n"
        XCTAssertNotEqual(try run("wrong\n"), 0)
        XCTAssertNotEqual(try run(answers.replacingOccurrences(of: "RECORDED", with: "missing")), 0)
        XCTAssertEqual(try run(answers), 0)
        let report = dir.appendingPathComponent("DieselCairn-NavKal-Report-\(job.id.uuidString.lowercased()).json")
        try job.checkReport(Data(contentsOf: report))
        XCTAssertNotEqual(try run(answers), 0)
    }
}
#endif
