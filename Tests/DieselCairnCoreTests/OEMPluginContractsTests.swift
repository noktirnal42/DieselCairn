import XCTest
import DieselCairnCore

final class OEMPluginContractsTests: XCTestCase {
    // MARK: - Valid contract

    func testValidSignedContractValidates() throws {
        let contract = ContractFixture().contract()

        XCTAssertNoThrow(try contract.validate())

        let manifest: OEMPluginManifest = contract
        XCTAssertEqual(manifest.identity.identifier, "plugin.example.contracts")
        XCTAssertEqual(manifest.programmingProjects.first?.target, FixtureValues.target)
    }

    func testContractCodingRoundTripPreservesEquality() throws {
        let contract = ContractFixture().contract()
        let data = try JSONEncoder.iso8601.encode(contract)
        let decoded = try JSONDecoder.iso8601.decode(OEMPluginContract.self, from: data)

        XCTAssertEqual(decoded, contract)
        XCTAssertNoThrow(try decoded.validate())
    }

    func testComponentCodingRoundTripsPreserveEquality() throws {
        let encoder = JSONEncoder.iso8601
        let decoder = JSONDecoder.iso8601

        let version = PluginVersion(major: 1, minor: 2, patch: 3, prerelease: "beta", build: "7")
        XCTAssertEqual(version.description, "1.2.3-beta+7")
        XCTAssertEqual(try decoder.decode(PluginVersion.self, from: encoder.encode(version)), version)

        let digest = ArtifactDigest(
            algorithm: .sha256,
            hexadecimalValue: String(repeating: "a", count: 64)
        )
        XCTAssertEqual(try decoder.decode(ArtifactDigest.self, from: encoder.encode(digest)), digest)

        let evidence = makeAuthorizationEvidenceRecord(
            identifier: "evidence.component",
            kind: .serviceOrder
        )
        XCTAssertEqual(
            try decoder.decode(AuthorizationApprovalEvidence.self, from: encoder.encode(evidence)),
            evidence
        )
    }

    // MARK: - Signature metadata

    func testContractWithoutSignatureIsRejected() {
        var fixture = ContractFixture()
        fixture.signature = nil

        assertValidationFails(
            fixture.contract(),
            expected: .missingPluginSignature
        )
    }

    func testContractWithIncompleteSignatureMetadataIsRejected() {
        var fixture = ContractFixture()
        fixture.signature = PluginSignature(
            algorithm: .ed25519,
            keyIdentifier: "   ",
            signatureValue: "deterministic-signature",
            signedContentDigest: FixtureValues.digest
        )

        assertValidationFails(
            fixture.contract(),
            expected: .invalidPluginSignature
        )
    }

    func testContractWithInvalidSignedContentDigestIsRejected() {
        var fixture = ContractFixture()
        fixture.signature = PluginSignature(
            algorithm: .ed25519,
            keyIdentifier: "test-key",
            signatureValue: "deterministic-signature",
            signedContentDigest: ArtifactDigest(
                algorithm: .sha256,
                hexadecimalValue: "not-a-valid-sha256-digest"
            )
        )

        assertValidationFails(
            fixture.contract(),
            expected: .invalidPluginSignature
        )
    }

    // MARK: - Identifier uniqueness

    func testDuplicateCapabilityIdentifierIsRejected() {
        var fixture = ContractFixture()
        fixture.capabilities.append(fixture.capabilities[0])

        assertValidationFails(
            fixture.contract(),
            expected: .duplicateIdentifier(
                kind: "capability",
                identifier: "capability.configuration-import"
            )
        )
    }

    func testDuplicateProgrammingProjectIdentifierIsRejected() {
        var fixture = ContractFixture()
        fixture.programmingProjects.append(fixture.programmingProjects[0])

        assertValidationFails(
            fixture.contract(),
            expected: .duplicateIdentifier(
                kind: "programming project",
                identifier: "project.supported"
            )
        )
    }

    func testDuplicateAuthorizationEvidenceIdentifierIsRejected() {
        var fixture = ContractFixture()
        fixture.authorizationEvidence.append(fixture.authorizationEvidence[0])

        assertValidationFails(
            fixture.contract(),
            expected: .duplicateIdentifier(
                kind: "authorization evidence",
                identifier: "authorization.programming"
            )
        )
    }

    func testDuplicateTargetIdentifierWithinCapabilityIsRejected() {
        var fixture = ContractFixture()
        fixture.capabilities[0] = PluginCapability(
            identifier: "capability.configuration-import",
            kind: .configurationImport,
            supportedTargets: [FixtureValues.target, FixtureValues.target]
        )

        assertValidationFails(
            fixture.contract(),
            expected: .duplicateIdentifier(
                kind: "target",
                identifier: FixtureValues.target.identifier
            )
        )
    }

    // MARK: - Targets and files

    func testManifestFileTargetMismatchIsRejected() {
        var fixture = ContractFixture()
        fixture.configurationManifests[0] = makeConfigurationManifest(
            file: makeFile(
                identifier: "file.configuration",
                target: FixtureValues.otherTarget
            )
        )

        assertValidationFails(
            fixture.contract(),
            expected: .targetFileMismatch(
                target: FixtureValues.target.description,
                file: "file.configuration"
            )
        )
    }

    func testManifestTargetNotSupportedByRequiredCapabilityIsRejected() {
        var fixture = ContractFixture()
        fixture.configurationManifests[0] = makeConfigurationManifest(
            target: FixtureValues.otherTarget,
            file: makeFile(
                identifier: "file.configuration",
                target: FixtureValues.otherTarget
            )
        )

        assertValidationFails(
            fixture.contract(),
            expected: .unsupportedTarget(
                target: FixtureValues.otherTarget.description,
                capability: "capability.configuration-import"
            )
        )
    }

    // MARK: - Media types

    func testManifestWithoutSupportedMediaTypesIsRejected() {
        var fixture = ContractFixture()
        fixture.configurationManifests[0] = makeConfigurationManifest(
            supportedMediaTypes: []
        )

        assertValidationFails(
            fixture.contract(),
            expected: .emptyField("configurationManifest.supportedMediaTypes")
        )
    }

    func testFileWithoutMediaTypeIsRejected() {
        var fixture = ContractFixture()
        fixture.configurationManifests[0] = makeConfigurationManifest(
            file: makeFile(
                identifier: "file.configuration",
                mediaType: ""
            )
        )

        assertValidationFails(
            fixture.contract(),
            expected: .emptyField("file.mediaType")
        )
    }

    func testFileWithMismatchedMediaTypeIsRejected() {
        var fixture = ContractFixture()
        fixture.configurationManifests[0] = makeConfigurationManifest(
            file: makeFile(
                identifier: "file.configuration",
                mediaType: "application/json"
            )
        )

        assertValidationFails(
            fixture.contract(),
            expected: .unsupportedMediaType(
                expected: ["application/octet-stream"],
                actual: "application/json"
            )
        )
    }

    // MARK: - Digests

    func testImportFileWithoutDigestIsRejected() {
        var fixture = ContractFixture()
        fixture.configurationManifests[0] = makeConfigurationManifest(
            file: makeFile(
                identifier: "file.configuration",
                digest: nil
            )
        )

        assertValidationFails(
            fixture.contract(),
            expected: .missingDigest("file.configuration")
        )
    }

    func testImportFileWithInvalidDigestIsRejected() {
        var fixture = ContractFixture()
        fixture.configurationManifests[0] = makeConfigurationManifest(
            file: makeFile(
                identifier: "file.configuration",
                digest: ArtifactDigest(
                    algorithm: .sha256,
                    hexadecimalValue: String(repeating: "A", count: 64)
                )
            )
        )

        assertValidationFails(
            fixture.contract(),
            expected: .invalidDigest("file.configuration")
        )
    }

    // MARK: - Programming safety gates

    func testMissingSafetyRequirementsAreRejected() {
        var fixture = ContractFixture()
        fixture.safetyRequirements = nil

        assertValidationFails(
            fixture.contract(),
            expected: .missingSafetyGate(.stablePower)
        )
    }

    func testMissingSafetyGateIsRejected() {
        var fixture = ContractFixture()
        fixture.safetyRequirements = makeSafetyRequirements(stablePower: nil)

        assertValidationFails(
            fixture.contract(),
            expected: .missingSafetyGate(.stablePower)
        )
    }

    func testPendingSafetyGateIsRejectedAsUnsatisfied() {
        var fixture = ContractFixture()
        fixture.safetyRequirements = makeSafetyRequirements(
            stablePower: SafetyGate(
                identifier: "gate.stable-power",
                kind: .stablePower,
                status: .pending,
                evidenceIdentifier: "evidence.stable-power"
            )
        )

        assertValidationFails(
            fixture.contract(),
            expected: .unsatisfiedSafetyGate(.stablePower)
        )
    }

    func testWaivedSafetyGateIsRejectedAsUnsatisfied() {
        var fixture = ContractFixture()
        fixture.safetyRequirements = makeSafetyRequirements(
            stablePower: SafetyGate(
                identifier: "gate.stable-power",
                kind: .stablePower,
                status: .waived,
                evidenceIdentifier: "evidence.stable-power"
            )
        )

        assertValidationFails(
            fixture.contract(),
            expected: .unsatisfiedSafetyGate(.stablePower)
        )
    }

    func testPendingOrWaivedAdditionalSafetyGateIsRejected() {
        for status in [SafetyGateStatus.pending, .waived] {
            var fixture = ContractFixture()
            fixture.safetyRequirements = makeSafetyRequirements(
                additionalGates: [
                    SafetyGate(
                        identifier: "gate.extra",
                        kind: .stablePower,
                        status: status,
                        evidenceIdentifier: "evidence.stable-power"
                    )
                ]
            )
            assertValidationFails(
                fixture.contract(),
                expected: .unsatisfiedAdditionalSafetyGate("gate.extra")
            )
        }
    }

    func testSafetyGateWithWrongKindIsRejected() {
        var fixture = ContractFixture()
        fixture.safetyRequirements = makeSafetyRequirements(
            recovery: SafetyGate(
                identifier: "gate.recovery",
                kind: .benchValidation,
                status: .satisfied,
                evidenceIdentifier: "evidence.bench-validation"
            )
        )

        assertValidationFails(
            fixture.contract(),
            expected: .safetyGateKindMismatch(
                expected: .recovery,
                actual: .benchValidation
            )
        )
    }

    func testSafetyGateWithoutEvidenceIdentifierIsRejected() {
        var fixture = ContractFixture()
        fixture.safetyRequirements = makeSafetyRequirements(
            stablePower: SafetyGate(
                identifier: "gate.stable-power",
                kind: .stablePower,
                status: .satisfied,
                evidenceIdentifier: "   "
            )
        )

        assertValidationFails(
            fixture.contract(),
            expected: .missingSafetyGateEvidence(.stablePower)
        )
    }

    // MARK: - Programming safety requirement details

    func testEveryMissingSafetyRequirementDetailIsRejected() {
        let cases: [(ProgrammingSafetyGateKind, ProgrammingSafetyRequirements)] = [
            (.stablePower, makeSafetyRequirements(stablePowerRequirement: nil)),
            (.backup, makeSafetyRequirements(backupRequirement: nil)),
            (.recovery, makeSafetyRequirements(recoveryRequirement: nil)),
            (.benchValidation, makeSafetyRequirements(benchValidationRequirement: nil)),
            (.postWriteVerification, makeSafetyRequirements(postWriteVerificationRequirement: nil))
        ]

        for (kind, requirements) in cases {
            var fixture = ContractFixture()
            fixture.safetyRequirements = requirements

            assertValidationFails(
                fixture.contract(),
                expected: .missingSafetyRequirement(kind)
            )
        }
    }

    func testMissingBackupRecordReferencedByBackupRequirementIsRejected() {
        var fixture = ContractFixture()
        fixture.moduleDumpBackupRecords = []
        fixture.safetyRequirements = makeSafetyRequirements(
            backupRequirement: BackupRequirement(
                backupRecordIdentifier: "record.backup"
            )
        )

        assertValidationFails(
            fixture.contract(),
            expected: .missingBackupRecord("record.backup")
        )
    }

    // MARK: - Programming authorization

    func testProgrammingProjectWithoutAuthorizationRequirementIsRejected() {
        var fixture = ContractFixture()
        fixture.programmingProjects[0] = makeProgrammingProject(
            requiredAuthorizationEvidenceIdentifiers: []
        )

        assertValidationFails(
            fixture.contract(),
            expected: .missingProgrammingAuthorization
        )
    }

    func testProgrammingProjectReferencingMissingAuthorizationEvidenceIsRejected() {
        var fixture = ContractFixture()
        fixture.programmingProjects[0] = makeProgrammingProject(
            requiredAuthorizationEvidenceIdentifiers: ["authorization.missing"]
        )

        assertValidationFails(
            fixture.contract(),
            expected: .missingAuthorizationEvidence("authorization.missing")
        )
    }

    func testProgrammingProjectWithRejectedAuthorizationEvidenceIsRejected() {
        var fixture = ContractFixture()
        replaceAuthorizationEvidence(
            in: &fixture,
            identifier: "authorization.programming",
            with: makeAuthorizationEvidenceRecord(
                identifier: "authorization.programming",
                status: .rejected
            )
        )

        assertValidationFails(
            fixture.contract(),
            expected: .unauthorizedEvidence("authorization.programming")
        )
    }

    func testProgrammingProjectWithOutOfScopeAuthorizationEvidenceIsRejected() {
        var fixture = ContractFixture()
        replaceAuthorizationEvidence(
            in: &fixture,
            identifier: "authorization.programming",
            with: makeAuthorizationEvidenceRecord(
                identifier: "authorization.programming",
                targetIdentifier: FixtureValues.otherTarget.identifier
            )
        )

        assertValidationFails(
            fixture.contract(),
            expected: .authorizationScopeMismatch(
                target: FixtureValues.target.identifier,
                evidence: "authorization.programming"
            )
        )
    }

    func testProgrammingProjectWithWrongAuthorizationScopeIsRejected() {
        var fixture = ContractFixture()
        replaceAuthorizationEvidence(
            in: &fixture,
            identifier: "authorization.programming",
            with: makeAuthorizationEvidenceRecord(
                identifier: "authorization.programming",
                scope: "diagnostics"
            )
        )

        assertValidationFails(
            fixture.contract(),
            expected: .invalidAuthorizationScope(
                expected: "programming",
                actual: "diagnostics",
                evidence: "authorization.programming"
            )
        )
    }

    func testExpiredProgrammingAuthorizationIsRejected() {
        var fixture = ContractFixture()
        replaceAuthorizationEvidence(
            in: &fixture,
            identifier: "authorization.programming",
            with: makeAuthorizationEvidenceRecord(
                identifier: "authorization.programming",
                expiresAt: FixtureValues.fixedDate.addingTimeInterval(-1)
            )
        )

        assertValidationFails(
            fixture.contract(),
            expected: .expiredAuthorizationEvidence("authorization.programming")
        )
    }

    func testInvalidAuthorizationDocumentDigestIsRejected() {
        var fixture = ContractFixture()
        replaceAuthorizationEvidence(
            in: &fixture,
            identifier: "authorization.programming",
            with: makeAuthorizationEvidenceRecord(
                identifier: "authorization.programming",
                documentDigest: ArtifactDigest(
                    algorithm: .sha256,
                    hexadecimalValue: "not-a-valid-sha256-digest"
                )
            )
        )

        assertValidationFails(
            fixture.contract(),
            expected: .invalidAuthorizationDocumentDigest("authorization.programming")
        )
    }

    // MARK: - Programming operations

    func testProgrammingModuleUsingOperationNotSupportedByProjectIsRejected() {
        var fixture = ContractFixture()
        fixture.programmingProjects[0] = makeProgrammingProject(
            modules: [
                ProgrammingModuleDescriptor(
                    identifier: "module.program",
                    target: FixtureValues.target,
                    file: makeFile(identifier: "file.program"),
                    operation: .eraseMemory
                )
            ],
            supportedOperations: [.program]
        )

        assertValidationFails(
            fixture.contract(),
            expected: .unsupportedProgrammingOperation(
                ProgrammingOperation.eraseMemory.rawValue
            )
        )
    }

    // MARK: - Calibration verification

    func testVerifiedCalibrationWithoutVerificationTimestampIsRejected() {
        var fixture = ContractFixture()
        fixture.calibrationMetadata[0] = makeCalibrationMetadata(
            verifiedAt: nil,
            checks: [makeCalibrationCheck(passed: true)]
        )

        assertValidationFails(
            fixture.contract(),
            expected: .invalidCalibrationVerification("metadata.calibration")
        )
    }

    func testVerifiedCalibrationWithoutChecksIsRejected() {
        var fixture = ContractFixture()
        fixture.calibrationMetadata[0] = makeCalibrationMetadata(checks: [])

        assertValidationFails(
            fixture.contract(),
            expected: .invalidCalibrationVerification("metadata.calibration")
        )
    }

    func testVerifiedCalibrationWithFailedCheckIsRejected() {
        var fixture = ContractFixture()
        fixture.calibrationMetadata[0] = makeCalibrationMetadata(
            checks: [makeCalibrationCheck(passed: false)]
        )

        assertValidationFails(
            fixture.contract(),
            expected: .invalidCalibrationVerification("metadata.calibration")
        )
    }

    func testCalibrationVerifiedBeforeImportIsRejected() {
        var fixture = ContractFixture()
        fixture.calibrationMetadata[0] = makeCalibrationMetadata(
            importedAt: FixtureValues.fixedDate,
            verifiedAt: FixtureValues.fixedDate.addingTimeInterval(-1)
        )

        assertValidationFails(
            fixture.contract(),
            expected: .invalidCalibrationVerification("metadata.calibration")
        )
    }

    // MARK: - Assertion helper

    private func assertValidationFails(
        _ contract: OEMPluginContract,
        expected: OEMPluginValidationError,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        do {
            try contract.validate()
            XCTFail("Expected validation error \(expected).", file: file, line: line)
        } catch let error as OEMPluginValidationError {
            XCTAssertEqual(error, expected, file: file, line: line)
        } catch {
            XCTFail(
                "Expected OEMPluginValidationError \(expected), received \(error).",
                file: file,
                line: line
            )
        }
    }
}

private extension JSONEncoder {
    static var iso8601: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }
}

private extension JSONDecoder {
    static var iso8601: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}

// MARK: - Deterministic fixtures

private enum FixtureValues {
    static let target = PluginTargetIdentity(
        scope: .module,
        identifier: "module.example.ecm",
        manufacturerIdentifier: "example-oem",
        modelIdentifier: "example-heavy-duty",
        modelYears: [2020, 2021]
    )

    static let otherTarget = PluginTargetIdentity(
        scope: .module,
        identifier: "module.other.ecm",
        manufacturerIdentifier: "example-oem",
        modelIdentifier: "other-heavy-duty",
        modelYears: [2022]
    )

    static let digest = ArtifactDigest(
        algorithm: .sha256,
        hexadecimalValue: String(repeating: "ab", count: 32)
    )

    static let signature = PluginSignature(
        algorithm: .ed25519,
        keyIdentifier: "test-key",
        signatureValue: "deterministic-signature",
        signedContentDigest: digest
    )

    static let fixedDate = Date(timeIntervalSince1970: 1_700_000_000)

    static let stablePowerGate = SafetyGate(
        identifier: "gate.stable-power",
        kind: .stablePower,
        status: .satisfied,
        evidenceIdentifier: "evidence.stable-power",
        summary: "Stable power was measured."
    )

    static let backupGate = SafetyGate(
        identifier: "gate.backup",
        kind: .backup,
        status: .satisfied,
        evidenceIdentifier: "evidence.backup",
        summary: "A verified module backup is available."
    )

    static let recoveryGate = SafetyGate(
        identifier: "gate.recovery",
        kind: .recovery,
        status: .satisfied,
        evidenceIdentifier: "evidence.recovery",
        summary: "The recovery procedure is approved."
    )

    static let benchValidationGate = SafetyGate(
        identifier: "gate.bench-validation",
        kind: .benchValidation,
        status: .satisfied,
        evidenceIdentifier: "evidence.bench-validation",
        summary: "Bench validation passed."
    )

    static let postWriteVerificationGate = SafetyGate(
        identifier: "gate.post-write-verification",
        kind: .postWriteVerification,
        status: .satisfied,
        evidenceIdentifier: "evidence.post-write-verification",
        summary: "Post-write readback passed."
    )

    static let stablePowerRequirement = StablePowerRequirement(
        minimumVoltage: 12.0,
        maximumVoltage: 16.0,
        maximumInterruptionMilliseconds: 100
    )

    static let backupRequirement = BackupRequirement(
        backupRecordIdentifier: "record.backup"
    )

    static let recoveryRequirement = RecoveryRequirement(
        procedureIdentifier: "procedure.recovery"
    )

    static let benchValidationRequirement = BenchValidationRequirement(
        validationEvidenceIdentifier: "evidence.bench-validation",
        acceptedFixtureIdentifiers: ["fixture.validation"]
    )

    static let postWriteVerificationRequirement = PostWriteVerificationRequirement(
        verificationEvidenceIdentifier: "evidence.post-write-verification",
        verificationSteps: ["Read back the module.", "Compare the readback digest."]
    )
}

private struct ContractFixture {
    var identity = PluginIdentity(
        identifier: "plugin.example.contracts",
        displayName: "Example ECM Plugin",
        publisherIdentifier: "publisher.example",
        version: PluginVersion(major: 1, minor: 2, patch: 3)
    )
    var signature: PluginSignature? = FixtureValues.signature
    var capabilities = makeCapabilities()
    var transportPlugins: [TransportPluginContract] = []
    var vehicleProfilePlugins: [OEMVehicleProfileContract] = []
    var protocolModules: [ProtocolModuleContract] = []
    var diagnosticInterfaces: [LocalDiagnosticInterface] = []
    var configurationManifests = [makeConfigurationManifest()]
    var moduleDumpBackupRecords = [makeModuleBackupRecord()]
    var pairingMetadata: [PairingMetadata] = []
    var calibrationMetadata = [makeCalibrationMetadata()]
    var programmingProjects = [makeProgrammingProject()]
    var safetyRequirements: ProgrammingSafetyRequirements? = makeSafetyRequirements()
    var authorizationEvidence = makeAuthorizationEvidenceRecords()

    func contract() -> OEMPluginContract {
        OEMPluginContract(
            identity: identity,
            signature: signature,
            capabilities: capabilities,
            transportPlugins: transportPlugins,
            vehicleProfilePlugins: vehicleProfilePlugins,
            protocolModules: protocolModules,
            diagnosticInterfaces: diagnosticInterfaces,
            configurationManifests: configurationManifests,
            moduleDumpBackupRecords: moduleDumpBackupRecords,
            pairingMetadata: pairingMetadata,
            calibrationMetadata: calibrationMetadata,
            programmingProjects: programmingProjects,
            safetyRequirements: safetyRequirements,
            authorizationEvidence: authorizationEvidence
        )
    }
}

private func makeCapabilities() -> [PluginCapability] {
    [
        PluginCapability(
            identifier: "capability.configuration-import",
            kind: .configurationImport,
            summary: "Imports configuration for the example ECM.",
            supportedTargets: [FixtureValues.target]
        ),
        PluginCapability(
            identifier: "capability.module-backup",
            kind: .moduleBackup,
            summary: "Backs up the example ECM.",
            supportedTargets: [FixtureValues.target]
        ),
        PluginCapability(
            identifier: "capability.calibration-import",
            kind: .calibrationImport,
            summary: "Imports calibration for the example ECM.",
            supportedTargets: [FixtureValues.target]
        ),
        PluginCapability(
            identifier: "capability.calibration-verification",
            kind: .calibrationVerification,
            summary: "Verifies calibration for the example ECM.",
            supportedTargets: [FixtureValues.target]
        ),
        PluginCapability(
            identifier: "capability.programming",
            kind: .programming,
            summary: "Programs the example ECM.",
            supportedTargets: [FixtureValues.target]
        )
    ]
}

private func makeFile(
    identifier: String,
    target: PluginTargetIdentity = FixtureValues.target,
    fileName: String? = nil,
    mediaType: String = "application/octet-stream",
    digest: ArtifactDigest? = FixtureValues.digest,
    byteCount: Int? = 1_024
) -> PluginFileIdentity {
    PluginFileIdentity(
        identifier: identifier,
        target: target,
        fileName: fileName ?? "\(identifier).bin",
        mediaType: mediaType,
        digest: digest,
        byteCount: byteCount
    )
}

private func makeConfigurationManifest(
    identifier: String = "manifest.configuration-import",
    operation: ConfigurationOperation = .importConfiguration,
    target: PluginTargetIdentity = FixtureValues.target,
    file: PluginFileIdentity? = nil,
    supportedMediaTypes: [String] = ["application/octet-stream"],
    requiredCapabilityIdentifier: String = "capability.configuration-import"
) -> ConfigurationImportExportManifest {
    ConfigurationImportExportManifest(
        identifier: identifier,
        operation: operation,
        target: target,
        file: file ?? makeFile(identifier: "file.configuration", target: target),
        supportedMediaTypes: supportedMediaTypes,
        requiredCapabilityIdentifier: requiredCapabilityIdentifier
    )
}

private func makeModuleBackupRecord(
    identifier: String = "record.backup",
    kind: ModuleDumpBackupKind = .backup,
    target: PluginTargetIdentity = FixtureValues.target,
    file: PluginFileIdentity? = nil,
    requiredCapabilityIdentifier: String = "capability.module-backup"
) -> ModuleDumpBackupRecord {
    ModuleDumpBackupRecord(
        identifier: identifier,
        kind: kind,
        target: target,
        file: file ?? makeFile(identifier: "file.backup", target: target),
        sourceAdapterIdentifier: "adapter.deterministic",
        capturedAt: FixtureValues.fixedDate,
        requiredCapabilityIdentifier: requiredCapabilityIdentifier
    )
}

private func makeCalibrationCheck(passed: Bool) -> CalibrationVerificationCheck {
    CalibrationVerificationCheck(
        identifier: "check.calibration",
        summary: "Calibration checksum matches.",
        passed: passed,
        evidenceReference: "evidence.calibration-check"
    )
}

private func makeCalibrationMetadata(
    identifier: String = "metadata.calibration",
    target: PluginTargetIdentity = FixtureValues.target,
    file: PluginFileIdentity? = nil,
    status: CalibrationVerificationStatus = .verified,
    importedAt: Date = FixtureValues.fixedDate,
    verifiedAt: Date? = FixtureValues.fixedDate.addingTimeInterval(60),
    checks: [CalibrationVerificationCheck]? = nil
) -> CalibrationImportVerificationMetadata {
    CalibrationImportVerificationMetadata(
        identifier: identifier,
        target: target,
        file: file ?? makeFile(identifier: "file.calibration", target: target),
        importedAt: importedAt,
        importCapabilityIdentifier: "capability.calibration-import",
        verificationCapabilityIdentifier: "capability.calibration-verification",
        verificationStatus: status,
        verifiedAt: verifiedAt,
        checks: checks ?? [makeCalibrationCheck(passed: true)]
    )
}

private func makeProgrammingProject(
    identifier: String = "project.supported",
    projectIdentifier: String = "example-reflash",
    target: PluginTargetIdentity = FixtureValues.target,
    modules: [ProgrammingModuleDescriptor]? = nil,
    supportedOperations: [ProgrammingOperation] = [.program, .readModuleIdentity],
    requiredCapabilityIdentifiers: [String] = ["capability.programming"],
    requiredAuthorizationEvidenceIdentifiers: [String] = ["authorization.programming"]
) -> SupportedProgrammingProject {
    SupportedProgrammingProject(
        identifier: identifier,
        projectIdentifier: projectIdentifier,
        target: target,
        modules: modules ?? [
            ProgrammingModuleDescriptor(
                identifier: "module.program",
                target: target,
                file: makeFile(identifier: "file.program", target: target),
                operation: .program
            )
        ],
        supportedOperations: supportedOperations,
        requiredCapabilityIdentifiers: requiredCapabilityIdentifiers,
        requiredAuthorizationEvidenceIdentifiers: requiredAuthorizationEvidenceIdentifiers
    )
}

private func makeSafetyRequirements(
    stablePower: SafetyGate? = FixtureValues.stablePowerGate,
    backup: SafetyGate? = FixtureValues.backupGate,
    recovery: SafetyGate? = FixtureValues.recoveryGate,
    benchValidation: SafetyGate? = FixtureValues.benchValidationGate,
    postWriteVerification: SafetyGate? = FixtureValues.postWriteVerificationGate,
    stablePowerRequirement: StablePowerRequirement? = FixtureValues.stablePowerRequirement,
    backupRequirement: BackupRequirement? = FixtureValues.backupRequirement,
    recoveryRequirement: RecoveryRequirement? = FixtureValues.recoveryRequirement,
    benchValidationRequirement: BenchValidationRequirement? = FixtureValues.benchValidationRequirement,
    postWriteVerificationRequirement: PostWriteVerificationRequirement? = FixtureValues.postWriteVerificationRequirement,
    additionalGates: [SafetyGate] = []
) -> ProgrammingSafetyRequirements {
    ProgrammingSafetyRequirements(
        stablePower: stablePower,
        backup: backup,
        recovery: recovery,
        benchValidation: benchValidation,
        postWriteVerification: postWriteVerification,
        stablePowerRequirement: stablePowerRequirement,
        backupRequirement: backupRequirement,
        recoveryRequirement: recoveryRequirement,
        benchValidationRequirement: benchValidationRequirement,
        postWriteVerificationRequirement: postWriteVerificationRequirement,
        additionalGates: additionalGates
    )
}

private func makeAuthorizationEvidenceRecord(
    identifier: String = "authorization.programming",
    kind: AuthorizationEvidenceKind = .customerAuthorization,
    status: AuthorizationEvidenceStatus = .approved,
    scope: String = "programming",
    targetIdentifier: String? = FixtureValues.target.identifier,
    issuer: String = "example-issuer",
    issuedAt: Date = FixtureValues.fixedDate,
    expiresAt: Date? = nil,
    documentDigest: ArtifactDigest? = nil
) -> AuthorizationApprovalEvidence {
    AuthorizationApprovalEvidence(
        identifier: identifier,
        kind: kind,
        status: status,
        scope: scope,
        targetIdentifier: targetIdentifier,
        issuer: issuer,
        issuedAt: issuedAt,
        expiresAt: expiresAt,
        documentDigest: documentDigest
    )
}

private func makeAuthorizationEvidenceRecords() -> [AuthorizationApprovalEvidence] {
    [
        makeAuthorizationEvidenceRecord(),
        makeAuthorizationEvidenceRecord(
            identifier: "evidence.stable-power",
            kind: .powerValidation,
            scope: "safety",
            targetIdentifier: nil
        ),
        makeAuthorizationEvidenceRecord(
            identifier: "evidence.backup",
            kind: .rollbackApproval,
            scope: "safety",
            targetIdentifier: nil
        ),
        makeAuthorizationEvidenceRecord(
            identifier: "evidence.recovery",
            kind: .rollbackApproval,
            scope: "safety",
            targetIdentifier: nil
        ),
        makeAuthorizationEvidenceRecord(
            identifier: "evidence.bench-validation",
            kind: .benchValidation,
            scope: "safety",
            targetIdentifier: nil
        ),
        makeAuthorizationEvidenceRecord(
            identifier: "evidence.post-write-verification",
            kind: .postWriteValidation,
            scope: "safety",
            targetIdentifier: nil
        )
    ]
}

private func replaceAuthorizationEvidence(
    in fixture: inout ContractFixture,
    identifier: String,
    with evidence: AuthorizationApprovalEvidence
) {
    guard let index = fixture.authorizationEvidence.firstIndex(where: { $0.identifier == identifier }) else {
        return
    }
    fixture.authorizationEvidence[index] = evidence
}
