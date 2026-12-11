import Foundation

/// Vehicle system a library document belongs to.
public enum DocumentSystem: String, Codable, CaseIterable, Identifiable, Sendable {
    case engine = "Engine"
    case transmission = "Transmission"
    case electrical = "Electrical / multiplex"
    case body = "Body / chassis"
    case brakes = "Brakes / ABS"
    case hvac = "HVAC"
    case steering = "Steering / suspension / axles"
    case instrument = "Instrument cluster"
    case modules = "Other modules"
    case calibration = "Calibration / configuration"
    case protocols = "Protocols / standards"
    case research = "Research notes"
    case vehicle = "This vehicle's records"
    case general = "General"

    public var id: String { rawValue }
    public var icon: String {
        switch self {
        case .engine: "engine.combustion"
        case .transmission: "gearshape.2"
        case .electrical: "bolt.horizontal"
        case .body: "bus"
        case .brakes: "brake.signal"
        case .hvac: "fanblades"
        case .steering: "steeringwheel"
        case .instrument: "gauge.with.dots.needle.67percent"
        case .modules: "cpu"
        case .calibration: "slider.horizontal.3"
        case .protocols: "point.3.connected.trianglepath.dotted"
        case .research: "text.magnifyingglass"
        case .vehicle: "doc.text.image"
        case .general: "doc"
        }
    }
}

public enum DocumentKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case manual = "Manual"
    case diagram = "Diagram"
    case bulletin = "Bulletin / TSB"
    case parts = "Parts catalog"
    case training = "Training / brochure"
    case form = "Form"
    case note = "Notes"
    case reference = "Reference"

    public var id: String { rawValue }
    public var icon: String {
        switch self {
        case .manual: "book.closed"
        case .diagram: "square.grid.3x3.topleft.filled"
        case .bulletin: "exclamationmark.bubble"
        case .parts: "shippingbox"
        case .training: "graduationcap"
        case .form: "doc.plaintext"
        case .note: "note.text"
        case .reference: "doc.text"
        }
    }
}

/// How well a document fits the selected vehicle.
public enum DocumentFit: String, Codable, Sendable {
    /// Carries identifying tags that match this vehicle (make, engine, transmission, model, record for this VIN).
    case vehicle
    /// Carries no vehicle-family tags (protocol standards, tool guides): useful for any vehicle.
    case general
    /// Carries identifying tags that do not match this vehicle (other engine, other model year range).
    case other
}

/// A file in the document library. Contains no file bytes; `relativePath` is relative to the library root.
public struct DocumentEntry: Identifiable, Codable, Hashable, Sendable {
    public var id: String { relativePath }
    public let relativePath: String
    public let title: String
    public let fileExtension: String
    public let sizeBytes: Int64
    public let system: DocumentSystem
    public let kind: DocumentKind
    /// Vehicle-family tags, e.g. `maxxforce-dt`, `allison-3000`, `ic-re`, or `vin:<VIN>` for owner records.
    public let tags: Set<String>
    /// Inclusive model years the document applies to, when its filename/folder says so.
    public let modelYears: ClosedRange<Int>?
    public let sha256: String?
    public let sourceURL: String?
    public let licenseNote: String?

    public init(relativePath: String, title: String, fileExtension: String, sizeBytes: Int64, system: DocumentSystem, kind: DocumentKind,
                tags: Set<String> = [], modelYears: ClosedRange<Int>? = nil, sha256: String? = nil, sourceURL: String? = nil, licenseNote: String? = nil) {
        self.relativePath = relativePath
        self.title = title
        self.fileExtension = fileExtension
        self.sizeBytes = sizeBytes
        self.system = system
        self.kind = kind
        self.tags = tags
        self.modelYears = modelYears
        self.sha256 = sha256
        self.sourceURL = sourceURL
        self.licenseNote = licenseNote
    }

    /// Whether this document applies to a vehicle described by `tags` and a model year.
    public func fit(vehicleTags: Set<String>, modelYear: Int?) -> DocumentFit {
        if let vinTag = tags.first(where: { $0.hasPrefix("vin:") }) {
            return vehicleTags.contains(vinTag) ? .vehicle : .other
        }
        if let years = modelYears, let modelYear, !years.contains(modelYear) { return .other }
        if tags.isEmpty { return .general }
        return tags.isDisjoint(with: vehicleTags) ? .other : .vehicle
    }
}

public struct DocumentFilter: Equatable, Sendable {
    public var query: String = ""
    public var system: DocumentSystem?
    public var kind: DocumentKind?
    public var includeGeneral: Bool = true
    public var includeOtherVehicles: Bool = false
    public init() {}
}

/// An immutable snapshot of the documents found under a library root.
public struct DocumentLibraryIndex: Sendable {
    public let rootPath: String
    public let entries: [DocumentEntry]
    public let generatedAt: Date

    public init(rootPath: String, entries: [DocumentEntry], generatedAt: Date = .now) {
        self.rootPath = rootPath
        self.entries = entries
        self.generatedAt = generatedAt
    }

    public func url(for entry: DocumentEntry) -> URL {
        URL(fileURLWithPath: rootPath).appendingPathComponent(entry.relativePath)
    }

    /// Entries visible for a vehicle under `filter`, best-fitting first.
    public func entries(forVehicleTags tags: Set<String>, modelYear: Int?, filter: DocumentFilter = DocumentFilter()) -> [(entry: DocumentEntry, fit: DocumentFit)] {
        let needle = filter.query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let words = needle.split(separator: " ").map(String.init)
        var out: [(DocumentEntry, DocumentFit)] = []
        for entry in entries {
            let fit = entry.fit(vehicleTags: tags, modelYear: modelYear)
            if fit == .other && !filter.includeOtherVehicles { continue }
            if fit == .general && !filter.includeGeneral { continue }
            if let system = filter.system, entry.system != system { continue }
            if let kind = filter.kind, entry.kind != kind { continue }
            if !words.isEmpty {
                let haystack = (entry.title + " " + entry.relativePath + " " + entry.system.rawValue + " " + entry.kind.rawValue).lowercased()
                if !words.allSatisfy({ haystack.contains($0) }) { continue }
            }
            out.append((entry, fit))
        }
        func rank(_ fit: DocumentFit) -> Int { fit == .vehicle ? 0 : (fit == .general ? 1 : 2) }
        return out.sorted {
            if rank($0.1) != rank($1.1) { return rank($0.1) < rank($1.1) }
            if $0.0.system != $1.0.system { return $0.0.system.rawValue < $1.0.system.rawValue }
            return $0.0.title.localizedCaseInsensitiveCompare($1.0.title) == .orderedAscending
        }
    }

    /// Document counts per system for a vehicle (this-vehicle plus general documents).
    public func systemCounts(forVehicleTags tags: Set<String>, modelYear: Int?) -> [DocumentSystem: Int] {
        var counts: [DocumentSystem: Int] = [:]
        for entry in entries where entry.fit(vehicleTags: tags, modelYear: modelYear) != .other { counts[entry.system, default: 0] += 1 }
        return counts
    }
}

public extension VehicleProfile {
    /// Normalized tags used to decide which library documents apply to this vehicle.
    /// Derived automatically from the VIN, decoded fields and the owner-confirmed identity.
    var documentTags: Set<String> {
        var tags: Set<String> = []
        let text = [make, model, vinDecodedModel, vinReportedModel, vinDecodedSeries, engine, transmissionSeries, transmissionModel]
            .joined(separator: " ").lowercased()
        let cleanedVIN = VehicleProfile.cleanedVIN(vin)

        if cleanedVIN.count >= 3 {
            let wmi = String(cleanedVIN.prefix(3))
            if wmi == "4DR" { tags.formUnion(["navistar", "ic-bus"]) }
            if ["1HV", "1HT", "3HA", "3HS", "1HS", "3HT", "2HS", "4NV"].contains(wmi) { tags.insert("navistar") }
        }
        if cleanedVIN.count == 17 { tags.insert("vin:\(cleanedVIN)") }
        if text.contains("international") || text.contains("navistar") || text.contains("icrp") || text.contains("ic bus") || text.contains("re300") || text.contains("pb305") {
            tags.insert("navistar")
        }
        if text.contains("re300") || text.contains("pb305") || text.contains("icrp") { tags.formUnion(["ic-bus", "ic-re"]) }
        if text.contains("re300") { tags.insert("re300") }
        if text.contains("pb305") { tags.insert("pb305") }
        if text.contains("maxxforce") && text.contains("dt") { tags.formUnion(["maxxforce-dt", "navistar-engine", "dt-family", "dt466"]) }
        if text.contains("dt466") || text.contains("dt 466") { tags.formUnion(["dt466", "dt-family", "navistar-engine"]) }
        if text.contains("allison") {
            tags.insert("allison")
            if text.contains("3000") || text.contains("md3060") { tags.insert("allison-3000") }
            if text.contains("pts") { tags.insert("allison-pts") }
            if text.contains("md3060") || text.contains("3060") { tags.insert("md3060") }
        }
        // The owner's bus is a 2009 International school bus with Diamond Logic multiplexing.
        if tags.contains("ic-bus") { tags.insert("diamond-logic") }
        return tags
    }

    var modelYearNumber: Int? { Int(year.trimmingCharacters(in: .whitespaces)) }

    static func cleanedVIN(_ vin: String) -> String { vin.filter { !$0.isWhitespace && $0 != "-" }.uppercased() }
}
