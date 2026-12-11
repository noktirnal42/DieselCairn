import XCTest
import DieselCairnModels
import DieselCairnCore

final class DocumentLibraryTests: XCTestCase {
    private func makeLibrary(_ files: [String: String]) throws -> URL {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("dc-lib-\(UUID().uuidString)")
        for (path, body) in files {
            let url = root.appendingPathComponent(path)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(body.utf8).write(to: url)
        }
        return root
    }

    private var bus: VehicleProfile {
        var profile = VehicleProfile()
        profile.vin = "1HTMMAAL99H111111"
        profile.year = "2009"
        return profile
    }

    func testVehicleTagsFromVINAndProfile() {
        let tags = bus.documentTags
        XCTAssertTrue(tags.isSuperset(of: ["navistar", "ic-bus", "ic-re", "maxxforce-dt", "allison", "allison-3000", "diamond-logic", "vin:1HTMMAAL99H111111"]))
        XCTAssertEqual(bus.modelYearNumber, 2009)
    }

    func testIndexerClassifiesSystemsKindsAndSkipsInstallersAndPartials() throws {
        let root = try makeLibrary([
            "manuals/engine_maxxforce_dt/service/MaxxForce_DT_Service_Manual.pdf": "x",
            "manuals/engine_maxxforce_dt/aftertreatment/maxxforce_epa10_aftertreatment.pdf": "x",
            "manuals/engine_maxxforce_dt/oldbook.pdf.part": "x",
            "manuals/transmission_allison_md3060/Allison_TS2973EN_WTEC_III_3000_4000_Troubleshooting.pdf": "x",
            "manuals/brakes_abs/Bendix_SD-13-4863_EC60_ABS.pdf": "x",
            "other/SAE_J1939_71_reference.pdf": "x",
            "software/allison/Allison_DOC_Installer.msi": "x",
            "software/readme.pdf": "x",
            "manuals/electrical_multiplex/_msi_hidden.xml": "x",
        ])
        defer { try? FileManager.default.removeItem(at: root) }
        let index = DocumentLibraryIndexer().index(root: root)
        let paths = Set(index.entries.map(\.relativePath))
        XCTAssertFalse(paths.contains(where: { $0.hasPrefix("software/") }), "installers/software must not be indexed")
        XCTAssertFalse(paths.contains(where: { $0.hasSuffix(".part") }))
        XCTAssertEqual(paths.count, 5)
        let trans = try XCTUnwrap(index.entries.first { $0.relativePath.contains("Troubleshooting") })
        XCTAssertEqual(trans.system, .transmission)
        XCTAssertEqual(trans.kind, .manual)
        XCTAssertTrue(trans.tags.contains("allison-3000"))
        let epa10 = try XCTUnwrap(index.entries.first { $0.relativePath.contains("epa10") })
        XCTAssertEqual(epa10.modelYears, 2010...2030)
        let j1939 = try XCTUnwrap(index.entries.first { $0.relativePath.contains("J1939") })
        XCTAssertEqual(j1939.system, .protocols)
        XCTAssertTrue(j1939.tags.isEmpty)
    }

    func testLibraryShowsOnlyDocumentsThatFitTheSelectedVehicle() throws {
        let root = try makeLibrary([
            "manuals/engine_maxxforce_dt/service/MaxxForce_DT_Service_Manual.pdf": "x",
            "manuals/engine_maxxforce_dt/aftertreatment/maxxforce_epa10_aftertreatment.pdf": "x",
            "manuals/engine_maxxforce_dt/legacy_dt466/DT466_Overhaul.pdf": "x",
            "manuals/transmission_allison_md3060/Allison_WTEC_III_Troubleshooting.pdf": "x",
            "other/SAE_J1939_71_reference.pdf": "x",
            "manuals/body_chassis/Cummins_ISB_Service.pdf": "x",
            "vehicle_docs/1HTMMAAL99H111111/title_notes.txt": "x",
            "vehicle_docs/4DRBWAAR00A000000/title_notes.txt": "x",
        ])
        defer { try? FileManager.default.removeItem(at: root) }
        let index = DocumentLibraryIndexer().index(root: root)
        let tags = bus.documentTags
        let visible = index.entries(forVehicleTags: tags, modelYear: 2009).map(\.entry.relativePath)
        XCTAssertTrue(visible.contains { $0.contains("MaxxForce_DT_Service_Manual") })
        XCTAssertTrue(visible.contains { $0.contains("Allison_WTEC_III") })
        XCTAssertTrue(visible.contains { $0.contains("SAE_J1939") }, "general references are shown by default")
        XCTAssertTrue(visible.contains { $0.contains("1HTMMAAL99H111111") })
        XCTAssertFalse(visible.contains { $0.contains("epa10") }, "post-2010 aftertreatment manual does not apply to a 2009 engine")
        XCTAssertFalse(visible.contains { $0.contains("4DRBWAAR00A000000") }, "another VIN's records must never show")

        var filter = DocumentFilter()
        filter.includeGeneral = false
        let strict = index.entries(forVehicleTags: tags, modelYear: 2009, filter: filter).map(\.fit)
        XCTAssertFalse(strict.contains(.general))

        filter = DocumentFilter()
        filter.includeOtherVehicles = true
        XCTAssertTrue(index.entries(forVehicleTags: tags, modelYear: 2009, filter: filter).contains { $0.fit == .other })

        filter = DocumentFilter()
        filter.query = "wtec troubleshooting"
        XCTAssertEqual(index.entries(forVehicleTags: tags, modelYear: 2009, filter: filter).count, 1)
    }

    func testManifestMetadataIsAttached() throws {
        let manifest = """
        [{"name":"Allison_Guide.pdf","sha256":"abc123","source_url":"https://example.invalid/g.pdf","license_notes":"owner archival copy"}]
        """
        let root = try makeLibrary(["manuals/transmission_allison_md3060/Allison_Guide.pdf": "x", "manuals/transmission_allison_md3060/MANIFEST.json": manifest])
        defer { try? FileManager.default.removeItem(at: root) }
        let entry = try XCTUnwrap(DocumentLibraryIndexer().index(root: root).entries.first)
        XCTAssertEqual(entry.sha256, "abc123")
        XCTAssertEqual(entry.sourceURL, "https://example.invalid/g.pdf")
        XCTAssertEqual(entry.licenseNote, "owner archival copy")
    }
}
