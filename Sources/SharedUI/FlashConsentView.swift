import SwiftUI
import iScanCore
import iScanModels

/// Consent screen presented before any live module unlock/flash/write action.
/// Records informed consent under 37 CFR 201.40(b)(13) for diagnosis, repair,
/// or lawful modification of this lawfully acquired vehicle.
struct FlashConsentView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var consentManager: FlashConsentManager

    let vehicleVIN: String
    let vehicleModel: String
    let moduleTarget: String
    let moduleIdentity: String

    @State private var lawfulPurpose: FlashConsentRecord.LawfulPurpose = .lawfulModification
    @State private var acknowledgments: [FlashConsentRecord.Acknowledgment: Bool] = Dictionary(
        uniqueKeysWithValues: FlashConsentRecord.Acknowledgment.allCases.map { ($0, false) }
    )
    @State private var operatorAcknowledged = false
    @State private var consentSaved = false
    @State private var saveError: String?

    private var allAcksTrue: Bool {
        FlashConsentRecord.Acknowledgment.allCases.allSatisfy { acknowledgments[$0] == true }
    }
    private var canConfirm: Bool {
        operatorAcknowledged && allAcksTrue
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("DieselCairn").font(.title2.bold()).foregroundStyle(DieselCairnBrand.accent)
                    Text("Live Module Write — Informed Consent")
                        .font(.headline).foregroundStyle(.white)

                    consentCard
                    purposeCard
                    acknowledgmentsCard
                    confirmationToggle

                    if let saveError {
                        Text(saveError).font(.footnote).foregroundStyle(DieselCairnBrand.accent).padding(.top, 6)
                    }

                    Button(action: saveConsent) {
                        Label("Record consent", systemImage: "checkmark.shield.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent).tint(DieselCairnBrand.actionFill)
                    .disabled(!canConfirm)
                    .padding(.top, 10)

                    if consentSaved {
                        Label("Consent recorded for this vehicle + module.", systemImage: "checkmark.circle.fill")
                            .font(.subheadline.weight(.medium)).foregroundStyle(DieselCairnBrand.success)
                            .padding(.top, 8)
                    }
                }
                .padding(22)
            }
            .navigationTitle("Consent")
#if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
#endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .background(DieselCairnBrand.canvas.ignoresSafeArea())
        }
    }

    private var consentCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Legal basis").font(.subheadline.weight(.semibold)).foregroundStyle(DieselCairnBrand.accent)
            Text("Circumvention of module access controls for the diagnosis, repair, or lawful modification of this lawfully acquired vehicle is permitted under **37 CFR 201.40(b)(13)** (DMCA 17 U.S.C. 1201 exemption). OEM authorization is not a precondition to circumvention.")
                .font(.subheadline).foregroundStyle(.white.opacity(0.9))
            Text("Target: \(vehicleModel) — VIN \(vehicleVIN.isEmpty ? "(not recorded)" : vehicleVIN) · Module: \(moduleTarget) · Identity: \(moduleIdentity.isEmpty ? "(not yet observed)" : moduleIdentity)")
                .font(.footnote).foregroundStyle(.white.opacity(0.7)).monospaced().padding(.top, 2)
        }
        .padding(14)
        .background(DieselCairnBrand.panel.opacity(0.6))
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    private var purposeCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Lawful purpose (required)").font(.subheadline.weight(.semibold)).foregroundStyle(DieselCairnBrand.accent)
            Picker("Purpose", selection: $lawfulPurpose) {
                ForEach(FlashConsentRecord.LawfulPurpose.allCases, id: \.self) { purpose in
                    Text(purpose.rawValue).tag(purpose)
                }
            }
            .pickerStyle(.segmented)
            Text("The circumvention must be a necessary step for diagnosis, repair, or lawful modification — not for unauthorized access to other copyrighted works, and not for programs accessed through a separate subscription service. Vehicle-side seed/key access is in scope; forging an OEM tool license, tool token, or subscription credential is not.")
                .font(.footnote).foregroundStyle(.white.opacity(0.7)).padding(.top, 4)
        }
        .padding(14)
        .background(DieselCairnBrand.panel.opacity(0.6))
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    private var acknowledgmentsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Acknowledgments (all required)").font(.subheadline.weight(.semibold)).foregroundStyle(DieselCairnBrand.accent)
            ForEach(FlashConsentRecord.Acknowledgment.allCases, id: \.self) { ack in
                Toggle(ack.rawValue, isOn: binding(for: ack))
                    .toggleStyle(.switch)
            }
            Text("Circumvention is not a defense to EPA/DOT or other applicable law. Confirm each modification's emissions legality before execution. No fabricated or unsigned OEM calibration will be written. Recovered seed/key algorithms stay in the private, gitignored provider and are never published or distributed.")
                .font(.footnote).foregroundStyle(.white.opacity(0.7)).padding(.top, 4)
        }
        .padding(14)
        .background(DieselCairnBrand.panel.opacity(0.6))
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    private var confirmationToggle: some View {
        Toggle("I confirm this consent is for this vehicle and module only, and that the information above is accurate.", isOn: $operatorAcknowledged)
            .toggleStyle(checkboxToggleStyle())
            .padding(.top, 4)
    }

    private func binding(for ack: FlashConsentRecord.Acknowledgment) -> Binding<Bool> {
        Binding(
            get: { acknowledgments[ack] ?? false },
            set: { acknowledgments[ack] = $0 }
        )
    }

    private func saveConsent() {
        let record = FlashConsentRecord(
            lawfulPurpose: lawfulPurpose,
            vehicleVIN: vehicleVIN,
            vehicleModel: vehicleModel,
            moduleTarget: moduleTarget,
            moduleIdentity: moduleIdentity,
            operatorAcknowledged: operatorAcknowledged,
            acknowledgments: acknowledgments
        )
        do {
            try consentManager.saveConsent(record)
            consentSaved = true
        } catch {
            saveError = "Failed to record consent: \(error.localizedDescription)"
        }
    }
}

// Checkbox-style toggle.
private struct checkboxToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button {
            configuration.isOn.toggle()
        } label: {
            HStack(spacing: 8) {
                Image(systemName: configuration.isOn ? "checkmark.square.fill" : "square")
                    .foregroundStyle(configuration.isOn ? DieselCairnBrand.success : Color.white.opacity(0.5))
                configuration.label
            }
        }
        .buttonStyle(.plain)
    }
}
