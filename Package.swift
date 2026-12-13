// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "DieselCairn",
    platforms: [.macOS(.v13), .iOS(.v16)],
    products: [
        .executable(name: "DieselCairnMac", targets: ["DieselCairnMac"]),
        .executable(name: "DieselCairnMobile", targets: ["DieselCairnMobile"]),
        .executable(name: "DieselCairnMCP", targets: ["DieselCairnMCP"]),
        .library(name: "DieselCairnCore", targets: ["DieselCairnCore"]),
        .library(name: "DieselCairnUI", targets: ["DieselCairnUI"]),
    ],
    targets: [
        .target(name: "DieselCairnModels", path: "Sources/DieselCairnModels", sources: ["VehicleModel.swift", "VehicleProfile.swift", "J1708Model.swift", "RangeEligibilityChecklist.swift", "ModulePairingInventory.swift", "DocumentLibrary.swift", "RangeIncreaseRequest.swift"]),
        .target(name: "DieselCairnCore", dependencies: ["DieselCairnModels"], path: "Sources/DieselCairnCore", sources: ["AdapterDriver.swift", "SLCANDriver.swift", "AdapterFrameCodec.swift", "ConnectionManager.swift", "DiagnosticSimulator.swift", "J1939Decoder.swift", "J1939DiagnosticCode.swift", "J1939Transport.swift", "J1939Discovery.swift", "OEMPluginContracts.swift", "DocumentLibraryIndexer.swift", "CandumpLogParser.swift", "ISOTPTransport.swift", "UDS27SecurityAccess.swift", "VINDecoder.swift", "FlashConsent.swift", "FlashTransport.swift", "NavKalJob.swift"]),
        .target(name: "DieselCairnUI", dependencies: ["DieselCairnCore", "DieselCairnModels"], path: "Sources/SharedUI", sources: ["DieselCairnRootView.swift", "Brand.swift", "FlashConsentView.swift", "NavKalView.swift", "FlashPackage.swift", "DocumentLibraryView.swift", "RangeRequestLetterView.swift"]),
        .executableTarget(name: "DieselCairnMac", dependencies: ["DieselCairnUI", "DieselCairnCore"], path: "Sources/MacOS", sources: ["AppMain.swift"]),
        .executableTarget(name: "DieselCairnMobile", dependencies: ["DieselCairnUI", "DieselCairnCore"], path: "Sources/iOS", sources: ["AppEntry.swift"]),
        .executableTarget(name: "DieselCairnMCP", dependencies: ["DieselCairnUI", "DieselCairnCore", "DieselCairnModels"], path: "Sources/MCP", sources: ["main.swift"]),
        .testTarget(name: "DieselCairnCoreTests", dependencies: ["DieselCairnCore", "DieselCairnModels", "DieselCairnUI"], path: "Tests/DieselCairnCoreTests", exclude: ["Fixtures"]),
    ]
)
