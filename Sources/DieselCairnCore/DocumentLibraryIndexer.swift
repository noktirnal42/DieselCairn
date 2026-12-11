import Foundation
import DieselCairnModels

/// Scans a library folder (for DieselCairn: the project's `archive/` tree) and classifies each document.
///
/// Classification is deterministic and based only on folder names, file names and optional `MANIFEST.json`
/// metadata (SHA-256, source URL, licence note). File contents are never read or uploaded.
public struct DocumentLibraryIndexer: Sendable {
    public static let documentExtensions: Set<String> = ["pdf", "txt", "md", "docx", "doc", "rtf", "html", "htm", "png", "jpg", "jpeg", "heic", "tif", "tiff", "svg", "xlsx", "csv"]
    /// Top-level folders that hold installers, scratch space or other non-document material.
    public static let excludedTopLevelFolders: Set<String> = ["software", ".work", "vm_exchange", "_partial_old"]

    public init() {}

    public func index(root: URL) -> DocumentLibraryIndex {
        let rootURL = root.standardizedFileURL
        let rootPath = rootURL.path
        let fm = FileManager.default
        var manifests: [String: [String: ManifestInfo]] = [:]   // directory path -> lowercase file name -> info
        var entries: [DocumentEntry] = []

        guard let walker = fm.enumerator(at: rootURL, includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey, .isDirectoryKey],
                                         options: [.skipsHiddenFiles, .skipsPackageDescendants]) else {
            return DocumentLibraryIndex(rootPath: rootPath, entries: [])
        }

        for case let url as URL in walker {
            let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey, .isDirectoryKey])
            let relative = Self.relativePath(of: url, rootPath: rootPath)
            let components = relative.split(separator: "/").map(String.init)
            if values?.isDirectory == true {
                if let first = components.first, components.count == 1, Self.excludedTopLevelFolders.contains(first) { walker.skipDescendants() }
                if let last = components.last, last.hasPrefix("extracted") || last.hasPrefix("_") { walker.skipDescendants() }
                continue
            }
            guard values?.isRegularFile == true else { continue }
            let name = url.lastPathComponent
            let ext = url.pathExtension.lowercased()
            if name == "MANIFEST.json" {
                manifests[(relative as NSString).deletingLastPathComponent] = Self.readManifest(url)
                continue
            }
            guard Self.documentExtensions.contains(ext), !name.hasPrefix("_"), !name.hasSuffix(".part") else { continue }
            if ext == "html" || ext == "htm", name.lowercased().hasPrefix("search_") { continue }
            let info = Self.classify(relativePath: relative, components: components, name: name, ext: ext)
            entries.append(DocumentEntry(
                relativePath: relative, title: info.title, fileExtension: ext, sizeBytes: Int64(values?.fileSize ?? 0),
                system: info.system, kind: info.kind, tags: info.tags, modelYears: info.years,
                sha256: nil, sourceURL: nil, licenseNote: nil))
        }

        // Second pass: attach manifest metadata (manifests may be walked before or after their files).
        entries = entries.map { entry in
            let ns = entry.relativePath as NSString
            guard let meta = manifests[ns.deletingLastPathComponent]?[ns.lastPathComponent.lowercased()] else { return entry }
            return DocumentEntry(relativePath: entry.relativePath, title: entry.title, fileExtension: entry.fileExtension, sizeBytes: entry.sizeBytes,
                                 system: entry.system, kind: entry.kind, tags: entry.tags, modelYears: entry.modelYears,
                                 sha256: meta.sha256, sourceURL: meta.sourceURL, licenseNote: meta.licenseNote)
        }
        return DocumentLibraryIndex(rootPath: rootPath, entries: entries)
    }

    // MARK: Manifest

    struct ManifestInfo { let sha256: String?; let sourceURL: String?; let licenseNote: String? }

    static func readManifest(_ url: URL) -> [String: ManifestInfo] {
        guard let data = try? Data(contentsOf: url), let json = try? JSONSerialization.jsonObject(with: data) else { return [:] }
        var items: [[String: Any]] = []
        if let array = json as? [[String: Any]] { items = array }
        else if let object = json as? [String: Any] {
            if let files = object["files"] as? [[String: Any]] { items = files }
            else if let artifacts = object["artifacts"] as? [[String: Any]] { items = artifacts }
        }
        var out: [String: ManifestInfo] = [:]
        for item in items {
            let name = (item["name"] as? String) ?? ((item["path"] as? String).map { ($0 as NSString).lastPathComponent })
            guard let name else { continue }
            let verification = item["verification"] as? [String: Any]
            out[name.lowercased()] = ManifestInfo(
                sha256: (item["sha256"] as? String) ?? (verification?["sha256"] as? String),
                sourceURL: (item["source_url"] as? String) ?? (item["official_url"] as? String) ?? (item["url"] as? String),
                licenseNote: (item["license_notes"] as? String) ?? (item["license"] as? String))
        }
        return out
    }

    // MARK: Classification

    struct Classification { let title: String; let system: DocumentSystem; let kind: DocumentKind; let tags: Set<String>; let years: ClosedRange<Int>? }

    static func relativePath(of url: URL, rootPath: String) -> String {
        let path = url.standardizedFileURL.path
        guard path.hasPrefix(rootPath) else { return url.lastPathComponent }
        return String(path.dropFirst(rootPath.count)).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    }

    static func classify(relativePath: String, components: [String], name: String, ext: String) -> Classification {
        let folder = components.dropLast().joined(separator: "/").lowercased()
        let lowerName = name.lowercased()
        let haystack = folder + "/" + lowerName
        let stem = (name as NSString).deletingPathExtension

        // Title: drop common vendor-code prefixes' underscores; keep the code for searchability.
        let title = stem.replacingOccurrences(of: "_", with: " ").replacingOccurrences(of: "  ", with: " ").trimmingCharacters(in: .whitespaces)

        var system: DocumentSystem
        var vinTag: String?
        switch components.first?.lowercased() ?? "" {
        case "manuals":
            switch components.dropFirst().first?.lowercased() ?? "" {
            case "engine_maxxforce_dt": system = .engine
            case "transmission_allison_md3060": system = .transmission
            case "electrical_multiplex": system = .electrical
            case "body_chassis": system = .body
            case "brakes_abs": system = .brakes
            case "hvac": system = .hvac
            case "steering_suspension_axles": system = .steering
            case "instrument_cluster_ipc": system = .instrument
            case "other_modules": system = .modules
            default: system = .general
            }
        case "calibration_config": system = .calibration
        case "forums_research": system = .research
        case "vehicle_docs":
            system = .vehicle
            if components.count > 2, let vin = Self.vinLike(components[1]) { vinTag = "vin:\(vin)" }
        case "diagrams": system = Self.systemFromKeywords(haystack) ?? .general
        default: system = Self.systemFromKeywords(haystack) ?? .general
        }
        if haystack.contains("j1939") || haystack.contains("j1708") || haystack.contains("j1587") || haystack.contains("rp1210") || haystack.contains("j2534") {
            if system == .general || system == .research { system = .protocols }
        }

        let kind: DocumentKind
        if ["wiring", "schematic", "circuit", "diagram", "pinout", "layout"].contains(where: haystack.contains) || components.first?.lowercased() == "diagrams" { kind = .diagram }
        else if ["tsb", "bulletin", "-sil", "sil_", "sil-", "techtip", "tech_tip", "recall"].contains(where: haystack.contains) { kind = .bulletin }
        else if haystack.contains("parts") && (haystack.contains("catalog") || haystack.contains("book")) { kind = .parts }
        else if ["training", "brochure", "course", "learning"].contains(where: haystack.contains) { kind = .training }
        else if ["form", "request", "eula", "order"].contains(where: lowerName.contains) { kind = .form }
        else if ext == "md" || ext == "txt" || folder.hasPrefix("forums_research") { kind = .note }
        else if ["manual", "guide", "operator", "troubleshoot", "service", "mechanic", "tips", "maintenance", "diagnos", "faq"].contains(where: haystack.contains) { kind = .manual }
        else { kind = .reference }

        var tags: Set<String> = []
        if let vinTag { tags.insert(vinTag) }
        if haystack.contains("maxxforce") || haystack.contains("maxforce") { tags.insert("maxxforce-dt") }
        if haystack.contains("dt466") || haystack.contains("dt_466") || haystack.contains("dt-466") || haystack.contains("legacy_dt") { tags.insert("dt466") }
        if haystack.contains("allison") { tags.insert("allison") }
        if haystack.contains("wtec") || haystack.contains("3000") || haystack.contains("md3060") || haystack.contains("pts") && haystack.contains("allison") { tags.insert("allison-3000") }
        if haystack.contains("md3060") { tags.insert("md3060") }
        if haystack.contains("navistar") || haystack.contains("international") { tags.insert("navistar") }
        if haystack.contains("icbus") || haystack.contains("ic_bus") || haystack.contains("ic bus") || haystack.contains("_re_") || haystack.contains("re300") || haystack.contains("pb305") { tags.insert("ic-bus") }
        if haystack.contains("diamond") || haystack.contains("_dlb") || haystack.contains("dlb_") || haystack.contains("multiplex") { tags.insert("diamond-logic") }
        // Folders that are already engine/transmission-specific for this project inherit that family when untagged.
        if tags.isEmpty {
            if components.dropFirst().first?.lowercased() == "engine_maxxforce_dt" { tags.insert("maxxforce-dt") }
            if components.dropFirst().first?.lowercased() == "transmission_allison_md3060" { tags.insert("allison-3000") }
            if components.dropFirst().first?.lowercased() == "electrical_multiplex" { tags.insert("diamond-logic") }
        }
        // Third-party standards and aftermarket tool guides intentionally stay untagged ("general").

        var years: ClosedRange<Int>?
        if haystack.contains("epa10") || haystack.contains("epa2010") || haystack.contains("epa13") || haystack.contains("epa2013") || haystack.contains("2013") && haystack.contains("maxxforce") { years = 2010...2030 }
        else if haystack.contains("epa07") || haystack.contains("epa2007") { years = 2007...2009 }

        return Classification(title: title, system: system, kind: kind, tags: tags, years: years)
    }

    static func systemFromKeywords(_ text: String) -> DocumentSystem? {
        if text.contains("maxxforce") || text.contains("engine") || text.contains("injector") || text.contains("aftertreatment") { return .engine }
        if text.contains("allison") || text.contains("transmission") || text.contains("wtec") { return .transmission }
        if text.contains("wiring") || text.contains("electrical") || text.contains("multiplex") || text.contains("diamond") { return .electrical }
        if text.contains("abs") || text.contains("brake") || text.contains("bendix") || text.contains("wabco") { return .brakes }
        if text.contains("hvac") || text.contains("heater") || text.contains("a/c") { return .hvac }
        if text.contains("axle") || text.contains("suspension") || text.contains("steering") || text.contains("hendrickson") { return .steering }
        if text.contains("cluster") || text.contains("gauge") { return .instrument }
        return nil
    }

    /// A 17-character VIN-shaped folder name, uppercased.
    static func vinLike(_ text: String) -> String? {
        let candidate = text.filter { !$0.isWhitespace && $0 != "-" }.uppercased()
        guard candidate.count == 17, candidate.allSatisfy({ $0.isLetter || $0.isNumber }), !candidate.contains(where: { "IOQ".contains($0) }) else { return nil }
        return candidate
    }
}
