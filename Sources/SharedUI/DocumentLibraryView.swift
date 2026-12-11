import SwiftUI
import QuickLook
import UniformTypeIdentifiers
import DieselCairnCore
import DieselCairnModels
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// Loads and filters the document library for the selected vehicle.
@MainActor
final class DocumentLibraryModel: ObservableObject {
    @Published private(set) var index: DocumentLibraryIndex?
    @Published private(set) var loading = false
    @Published private(set) var message: String?
    @AppStorage("dieselcairn.libraryPath") private var storedPath = ""
    @AppStorage("dieselcairn.libraryBookmark") private var storedBookmark = ""
    private var scopedURL: URL?

    var rootPath: String? { index?.rootPath ?? (storedPath.isEmpty ? nil : storedPath) }

    /// Locations tried when nothing has been chosen yet (development runs from the project folder).
    private func candidateRoots() -> [URL] {
        var urls: [URL] = []
        if let env = ProcessInfo.processInfo.environment["DIESELCAIRN_LIBRARY"], !env.isEmpty { urls.append(URL(fileURLWithPath: env)) }
        if !storedPath.isEmpty { urls.append(URL(fileURLWithPath: storedPath)) }
        urls.append(URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("archive"))
        if let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first {
            urls.append(docs.appendingPathComponent("DieselCairn/Library"))
        }
        return urls
    }

    func reload() {
        loading = true
        message = nil
        resolveBookmarkIfNeeded()
        let candidates = candidateRoots()
        Task {
            let result: DocumentLibraryIndex? = await Task.detached(priority: .userInitiated) {
                for url in candidates {
                    var isDirectory: ObjCBool = false
                    if FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory), isDirectory.boolValue {
                        return DocumentLibraryIndexer().index(root: url)
                    }
                }
                return nil
            }.value
            index = result
            loading = false
            if result == nil { message = "No document library folder found. Choose the folder that holds your manuals, diagrams and service documents." }
            else if result?.entries.isEmpty == true { message = "The chosen folder has no documents yet." }
        }
    }

    func choose(_ url: URL) {
        scopedURL?.stopAccessingSecurityScopedResource()
        _ = url.startAccessingSecurityScopedResource()
        scopedURL = url
        storedPath = url.path
#if os(macOS)
        let options: URL.BookmarkCreationOptions = [.withSecurityScope]
#else
        let options: URL.BookmarkCreationOptions = []
#endif
        if let data = try? url.bookmarkData(options: options, includingResourceValuesForKeys: nil, relativeTo: nil) { storedBookmark = data.base64EncodedString() }
        reload()
    }

    private func resolveBookmarkIfNeeded() {
        guard scopedURL == nil, !storedBookmark.isEmpty, let data = Data(base64Encoded: storedBookmark) else { return }
        var stale = false
#if os(macOS)
        let options: URL.BookmarkResolutionOptions = [.withSecurityScope]
#else
        let options: URL.BookmarkResolutionOptions = []
#endif
        if let url = try? URL(resolvingBookmarkData: data, options: options, relativeTo: nil, bookmarkDataIsStale: &stale) {
            _ = url.startAccessingSecurityScopedResource()
            scopedURL = url
            storedPath = url.path
        }
    }
}

struct DocumentLibraryView: View {
    let profile: VehicleProfile
    @StateObject private var model = DocumentLibraryModel()
    @State private var filter = DocumentFilter()
    @State private var previewURL: URL?
    @State private var choosingFolder = false

    private var tags: Set<String> { profile.documentTags }
    private var maskedVIN: String {
        let vin = VehicleProfile.cleanedVIN(profile.vin)
        return vin.count == 17 ? "\(vin.prefix(3))…\(vin.suffix(3))" : "no VIN entered"
    }

    var body: some View {
        let results = model.index?.entries(forVehicleTags: tags, modelYear: profile.modelYearNumber, filter: filter) ?? []
        let counts = model.index?.systemCounts(forVehicleTags: tags, modelYear: profile.modelYearNumber) ?? [:]
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                header(total: counts.values.reduce(0, +))
                controls(counts: counts)
                if model.loading && model.index == nil {
                    ProgressView("Indexing documents…").frame(maxWidth: .infinity).padding(.top, 30)
                } else if results.isEmpty {
                    emptyState
                } else {
                    SurfaceCard {
                        ForEach(Array(results.enumerated()), id: \.element.entry.id) { offset, result in
                            if offset > 0 { Divider().overlay(DieselCairnBrand.border) }
                            row(result.entry, fit: result.fit)
                        }
                    }
                    Text("\(results.count) shown · documents stay on this device and are never uploaded")
                        .font(.caption2).foregroundStyle(DieselCairnBrand.muted)
                }
            }
            .padding(20)
        }
        .navigationTitle("Document library")
        .onAppear { if model.index == nil { model.reload() } }
        .quickLookPreview($previewURL)
        .fileImporter(isPresented: $choosingFolder, allowedContentTypes: [.folder]) { result in
            if case .success(let url) = result { model.choose(url) }
        }
    }

    private func header(total: Int) -> some View {
        HStack(alignment: .center, spacing: 14) {
            VStack(alignment: .leading, spacing: 5) {
                SectionEyebrow(text: "DOCUMENT LIBRARY")
                Text(profile.displayTitle).font(.system(size: 25, weight: .semibold))
                Text("Auto-matched to this vehicle · VIN \(maskedVIN) · \(profile.engine) · \(profile.transmissionSeries)")
                    .font(.subheadline).foregroundStyle(DieselCairnBrand.muted)
            }
            Spacer(minLength: 12)
            VStack(alignment: .trailing, spacing: 6) {
                StatusPill(text: "\(total) documents", color: total > 0 ? DieselCairnBrand.success : DieselCairnBrand.muted)
                Button { model.reload() } label: { Label("Rescan", systemImage: "arrow.clockwise") }
                    .buttonStyle(.bordered).controlSize(.small)
                    .accessibilityHint("Reads the library folder again")
            }
        }
        .padding(.top, 8)
    }

    private func controls(counts: [DocumentSystem: Int]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: "magnifyingglass").foregroundStyle(DieselCairnBrand.muted)
                TextField("Search manuals, diagrams, codes, part numbers", text: $filter.query)
                    .textFieldStyle(.plain)
                    .accessibilityLabel("Search documents")
                if !filter.query.isEmpty {
                    Button { filter.query = "" } label: { Image(systemName: "xmark.circle.fill") }
                        .buttonStyle(.plain).foregroundStyle(DieselCairnBrand.muted).accessibilityLabel("Clear search")
                }
            }
            .padding(10)
            .background(DieselCairnBrand.panel, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(DieselCairnBrand.border))

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    chip("All systems", icon: "square.grid.2x2", selected: filter.system == nil) { filter.system = nil }
                    ForEach(DocumentSystem.allCases.filter { (counts[$0] ?? 0) > 0 }) { system in
                        chip("\(system.rawValue) · \(counts[system] ?? 0)", icon: system.icon, selected: filter.system == system) {
                            filter.system = filter.system == system ? nil : system
                        }
                    }
                }
            }

            HStack(spacing: 16) {
                Picker("Type", selection: $filter.kind) {
                    Text("All types").tag(DocumentKind?.none)
                    ForEach(DocumentKind.allCases) { Text($0.rawValue).tag(DocumentKind?.some($0)) }
                }
                .pickerStyle(.menu).fixedSize()
                Toggle("General references", isOn: $filter.includeGeneral).toggleStyle(.switch).controlSize(.small)
                Toggle("Other vehicles", isOn: $filter.includeOtherVehicles).toggleStyle(.switch).controlSize(.small)
                Spacer()
                Button { choosingFolder = true } label: { Label("Library folder…", systemImage: "folder") }
                    .buttonStyle(.bordered).controlSize(.small)
            }
            .font(.caption)
            if let path = model.rootPath {
                Text(path).font(.system(size: 10, design: .monospaced)).foregroundStyle(DieselCairnBrand.muted).lineLimit(1).truncationMode(.middle)
            }
        }
    }

    private func chip(_ title: String, icon: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon).font(.caption).padding(.horizontal, 10).padding(.vertical, 6)
                .background(selected ? DieselCairnBrand.accent.opacity(0.22) : DieselCairnBrand.panel, in: Capsule())
                .overlay(Capsule().stroke(selected ? DieselCairnBrand.accent : DieselCairnBrand.border))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func row(_ entry: DocumentEntry, fit: DocumentFit) -> some View {
        Button {
            if let url = model.index?.url(for: entry) { previewURL = url }
        } label: {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: entry.kind.icon).frame(width: 24).foregroundStyle(DieselCairnBrand.accent)
                VStack(alignment: .leading, spacing: 3) {
                    Text(entry.title).font(.callout.weight(.medium)).multilineTextAlignment(.leading).lineLimit(2)
                    Text("\(entry.system.rawValue) · \(entry.kind.rawValue) · \(entry.fileExtension.uppercased()) · \(ByteCountFormatter.string(fromByteCount: entry.sizeBytes, countStyle: .file))")
                        .font(.caption).foregroundStyle(DieselCairnBrand.muted)
                    if let license = entry.licenseNote {
                        Text(license).font(.caption2).foregroundStyle(DieselCairnBrand.muted).lineLimit(1)
                    }
                }
                Spacer(minLength: 8)
                fitBadge(fit)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            if let source = entry.sourceURL { Button("Copy source URL") { copy(source) } }
            if let hash = entry.sha256 { Button("Copy SHA-256") { copy(hash) } }
#if os(macOS)
            if let url = model.index?.url(for: entry) {
                Button("Reveal in Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
            }
#endif
        }
        .accessibilityLabel("\(entry.title), \(entry.system.rawValue), \(entry.kind.rawValue)")
        .accessibilityHint("Opens a preview")
    }

    private func fitBadge(_ fit: DocumentFit) -> some View {
        switch fit {
        case .vehicle: StatusPill(text: "This vehicle", color: DieselCairnBrand.success)
        case .general: StatusPill(text: "General", color: DieselCairnBrand.muted)
        case .other: StatusPill(text: "Other vehicle", color: DieselCairnBrand.warning)
        }
    }

    private var emptyState: some View {
        SurfaceCard {
            Image(systemName: "books.vertical").font(.largeTitle).foregroundStyle(DieselCairnBrand.muted)
            Text(model.message ?? "No documents match these filters.").font(.callout)
            Text("Add manuals, wiring diagrams and service documents to the library folder. DieselCairn shows only the ones that apply to the selected vehicle, matched from its VIN, engine and transmission.")
                .font(.caption).foregroundStyle(DieselCairnBrand.muted)
            Button { choosingFolder = true } label: { Label("Choose library folder…", systemImage: "folder") }.buttonStyle(.borderedProminent)
        }
    }

    private func copy(_ text: String) {
#if os(macOS)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
#else
        UIPasteboard.general.string = text
#endif
    }
}
