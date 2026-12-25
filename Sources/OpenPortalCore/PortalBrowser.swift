import Foundation
import Network

public struct DiscoveredMac: Equatable, Identifiable, Sendable {
    public var id: String
    public var name: String
    public var endpointDescription: String

    public init(id: String, name: String, endpointDescription: String) {
        self.id = id
        self.name = name
        self.endpointDescription = endpointDescription
    }
}

public final class PortalBrowser: @unchecked Sendable {
    public var onUpdate: (([DiscoveredMac], [NWEndpoint]) -> Void)?

    private let queue = DispatchQueue(label: "app.openportal.browser")
    private var browser: NWBrowser?
    private var endpoints: [String: NWEndpoint] = [:]

    public init() {}

    public func start() {
        let descriptor = NWBrowser.Descriptor.bonjour(type: OpenPortalBonjour.serviceType, domain: nil)
        let parameters = NWParameters.tcp
        parameters.includePeerToPeer = true
        let browser = NWBrowser(for: descriptor, using: parameters)
        browser.stateUpdateHandler = { _ in }
        browser.browseResultsChangedHandler = { [weak self] results, _ in
            guard let self else { return }
            var discovered: [DiscoveredMac] = []
            var map: [String: NWEndpoint] = [:]
            for result in results {
                let name: String
                switch result.endpoint {
                case .service(let serviceName, _, _, _):
                    name = serviceName
                default:
                    name = "Mac"
                }
                let id = String(describing: result.endpoint)
                map[id] = result.endpoint
                discovered.append(DiscoveredMac(id: id, name: name, endpointDescription: id))
            }
            self.endpoints = map
            self.onUpdate?(discovered.sorted { $0.name < $1.name }, Array(map.values))
        }
        browser.start(queue: queue)
        self.browser = browser
    }

    public func endpoint(id: String) -> NWEndpoint? {
        endpoints[id]
    }

    public func stop() {
        browser?.cancel()
        browser = nil
        endpoints.removeAll()
    }
}
