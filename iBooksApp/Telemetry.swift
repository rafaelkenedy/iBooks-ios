import Foundation
import IBooksCore
@preconcurrency import MetricKit
import OSLog

final class Telemetry: NSObject, MXMetricManagerSubscriber, Sendable {
    private struct Event: Encodable {
        let name: String
        let variant: String?
        var count: Int? = nil
    }

    private let endpoint: URL?
    private let client = RESTClient()
    private let logger = Logger(subsystem: "com.rafael.ibooks.ios", category: "telemetry")

    init(endpoint: URL?) {
        self.endpoint = endpoint
        super.init()
        MXMetricManager.shared.add(self)
    }

    deinit { MXMetricManager.shared.remove(self) }

    func record(_ name: String, variant: String) {
        send(Event(name: name, variant: variant))
    }

    func didReceive(_ payloads: [MXDiagnosticPayload]) {
        let count = payloads.reduce(0) { $0 + ($1.crashDiagnostics?.count ?? 0) }
        if count > 0 { send(Event(name: "crashDiagnostic", variant: nil, count: count)) }
    }

    private func send(_ event: Event) {
        logger.info("iBooks event: \(event.name, privacy: .public)")
        guard let endpoint else { return }
        Task {
            do {
                var request = URLRequest(url: endpoint, timeoutInterval: 10)
                request.httpMethod = "POST"
                request.setValue("application/json", forHTTPHeaderField: "Content-Type")
                request.httpBody = try JSONEncoder().encode(event)
                _ = try await client.data(for: request)
            } catch {
                logger.debug("Telemetry delivery failed")
            }
        }
    }
}
