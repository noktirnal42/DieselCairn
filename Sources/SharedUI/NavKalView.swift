import SwiftUI
import UniformTypeIdentifiers
import DieselCairnCore
import DieselCairnModels

struct NavKalView: View {
    let profile: VehicleProfile
    @State private var requested = ""
    @State private var job: NavKalJob?
    @State private var document = FlashPackageDocument()
    @State private var exporting = false
    @State private var importing = false
    @State private var status = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("NavKal · Windows handoff").font(.headline)
            Text("Export an ECM worksheet for the Windows assistant. Only NavKal performs programming. Keep this view open to compare the operator report.")
                .font(.subheadline)
            TextField("Requested OEM calibration ID", text: $requested).textFieldStyle(.roundedBorder)
            HStack {
                Button("Export worksheet") {
                    do {
                        let next = try NavKalJob(profile: profile, requested: requested)
                        document = FlashPackageDocument(data: try JSONEncoder().encode(next))
                        job = next
                        status = ""
                        exporting = true
                    } catch { status = error.localizedDescription }
                }
                Button("Compare report") { importing = true }.disabled(job == nil)
            }.buttonStyle(.bordered)
            if !status.isEmpty { Text(status).font(.caption) }
        }
        .onChange(of: requested) { _ in reset() }
        .onChange(of: profile) { _ in reset() }
        .fileExporter(isPresented: $exporting, document: document, contentType: .json,
                      defaultFilename: "DieselCairn-NavKal-Job") { result in
            if case .failure(let error) = result { reset(); status = error.localizedDescription }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            do {
                guard let job else { return }
                let url = try result.get()
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                let file = try FileHandle(forReadingFrom: url)
                defer { try? file.close() }
                let data = try file.read(upToCount: 65537) ?? Data()
                guard data.count <= 65536 else { throw NavKalJob.Failure.mismatch }
                try job.checkReport(data)
                status = "Operator report matches this worksheet. No independent ECU readback was performed."
            } catch { status = error.localizedDescription }
        }
    }

    private func reset() { job = nil; status = "" }
}
