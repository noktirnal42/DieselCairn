import Foundation

extension DiagnosticSimulator {
    /// Converts the isolated bench state into a reflash dry-run snapshot.
    ///
    /// The numeric power value remains a simulator fixture input. It is not a vehicle
    /// requirement and does not establish a live programming session.
    @MainActor
    public func reflashSimulatorSnapshot(for module: ReflashModuleKind) -> ReflashSimulatorSnapshot {
        ReflashSimulatorSnapshot(
            isSessionRunning: isRunning,
            virtualAdapterConnected: virtualAdapterConnected,
            adapterHardwareHealthy: adapterMCUPowered
                && canControllerPowered
                && transceiverConnected
                && adapterFirmwareRunning,
            adapterHeartbeatAlive: adapterMCUPowered && adapterFirmwareRunning,
            adapterAndBusBitratesMatch: bitrate == busBitrate,
            moduleNodeOnline: module == .engineECM ? ecuNodeOnline : tcmNodeOnline,
            ignitionState: .run,
            supplyVoltage: simulatedSupplyVoltage,
            maximumPowerInterruptionMilliseconds: 0,
            fixtureIdentifier: "diagnostic-simulator.default"
        )
    }
}
