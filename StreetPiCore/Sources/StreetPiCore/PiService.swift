import Foundation

/// Pi-hosted software and the local jobs that support it. A dashboard is not a monitor.
public enum PiService: String, CaseIterable, Identifiable, Sendable {
    case piHole = "Pi-hole"
    case unbound = "Unbound"
    case address = "DuckDNS updater"
    case netdata = "Netdata"
    case kuma = "Uptime Kuma"
    case backup = "Weekly SD backup"
    case streams = "AIOStreams"
    case proxy = "MediaFlow Proxy"
    case metadata = "AIOMetadata"
    case assistant = "Home Assistant"
    case homeKit = "HomeKit bridges"
    case matter = "Matter Server"
    case rustDesk = "RustDesk server"
    case site = "thestreetfam.com"
    case letters = "Letters with Lucy"

    public var id: Self { self }

    public enum Section: String, CaseIterable, Identifiable, Sendable {
        case dns = "DNS & address"
        case monitoring = "Monitoring & backup"
        case streaming = "Streaming"
        case smartHome = "Smart home"
        case remote = "Remote help"
        case sites = "Websites"

        public var id: Self { self }
        public var services: [PiService] { PiService.allCases.filter { $0.section == self } }
    }

    public var section: Section {
        switch self {
        case .piHole, .unbound, .address: .dns
        case .netdata, .kuma, .backup: .monitoring
        case .streams, .proxy, .metadata: .streaming
        case .assistant, .homeKit, .matter: .smartHome
        case .rustDesk: .remote
        case .site, .letters: .sites
        }
    }

    public var purpose: String {
        switch self {
        case .piHole: "Check lookups, pause filtering or change one exact rule for the house."
        case .unbound: "Resolves names for Pi-hole. If both DNS checks fail, start with the resolver."
        case .address: "Checks whether the home address matches DuckDNS and the updater is running."
        case .netdata: "Inspect the Pi’s readings, chart history and container activity."
        case .kuma: "Read the house status page and inspect the last check for each monitor."
        case .backup: "The weekly job reports to Kuma after copying the SD card. A check-in is not a restore test."
        case .streams: "Sources, sorting and filters. Compare the Pi with its public route."
        case .proxy: "Transfers streams. Check both routes and the reverse proxy before changing a source."
        case .metadata: "Provides posters and details. Check the service and its Redis store together."
        case .assistant: "Dwains Dashboard and HACS share this server. These checks cover the server, not each add-on."
        case .homeKit: "Check the bridge and individual accessory listeners. An open port does not prove pairing."
        case .matter: "Compare the Matter container and its listener before troubleshooting a device."
        case .rustDesk: "Compare the ID server with the relay. Both support remote sessions."
        case .site: "Test the family site over its public address. A response may come from an edge cache."
        case .letters: "Test the game’s page separately from the family homepage."
        }
    }

    /// What this phone cannot change with the APIs it already reaches. Shown on the diagnostic page.
    public var missingControl: String {
        switch self {
        case .piHole:
            "This phone can pause filtering, add one exact block or allow, and update the lists. "
                + "At home or through the live gateway, it can also turn rules on or off, remove rules, "
                + "and edit lists, groups and client records. Local names need permission from Pi-hole."
        case .unbound:
            "This phone can check Unbound. It cannot restart the resolver."
        case .address:
            "This phone can check the public address. It cannot change DuckDNS or the updater."
        case .netdata:
            "This phone can read Netdata. It cannot change alerts, charts, or settings."
        case .kuma:
            "This phone can read the status page. It cannot pause a monitor or start a new check."
        case .backup:
            "This phone can read the backup check-in. It cannot start a backup."
        case .streams:
            "This phone can check AIOStreams. It cannot change sources, sorting, or filters."
        case .proxy:
            "This phone can check MediaFlow. It cannot change the proxy."
        case .metadata:
            "This phone can check AIOMetadata. It cannot change posters, details, or Redis."
        case .assistant:
            "The house dashboard uses HTTP. Pi Stats won’t send a login over that connection, "
                + "and it cannot control devices from this page."
        case .homeKit:
            "This phone can check the bridges. It cannot pair an accessory or restart a bridge."
        case .matter:
            "This phone can check Matter Server. It cannot pair a device or restart the server."
        case .rustDesk:
            "This phone can check the ID server and the relay. It cannot restart either one."
        case .site:
            "This phone can open the family site. It cannot change the site."
        case .letters:
            "This phone can open the game page. It cannot change the site."
        }
    }

    /// Only fixed HTTPS entry points. Never derive browser or request URLs from Kuma or the gateway.
    public var webPage: URL? {
        switch self {
        case .streams: URL(string: "https://aio.boxguy.duckdns.org:8443/")
        case .proxy: URL(string: "https://boxguy.duckdns.org:8443/")
        case .metadata: URL(string: "https://meta.boxguy.duckdns.org:8443/")
        case .site: URL(string: "https://thestreetfam.com/")
        case .letters: URL(string: "https://thestreetfam.com/letterswithlucy")
        default: nil
        }
    }

    public func permitsWebAccess(atHome: Bool, live: Bool) -> Bool {
        live && webPage != nil && (atHome || section == .sites)
    }

    struct Monitor {
        let kind: ServiceKind
        let name: String
        let role: ServiceCheck.Role

        init(_ kind: ServiceKind, _ name: String, _ role: ServiceCheck.Role) {
            self.kind = kind
            self.name = name
            self.role = role
        }
    }

    var monitors: [Monitor] {
        switch self {
        case .piHole: [Monitor(.internet, "Pi-hole DNS", .service)]
        case .unbound: [Monitor(.internet, "Unbound", .service)]
        case .address: [
            Monitor(.internet, StatusPageCopy.addressMonitor, .service),
            Monitor(.media, "Container: mediaflow-duckdns", .component),
        ]
        case .backup: [Monitor(.backup, StatusPageCopy.backupMonitor, .service)]
        case .streams: [
            Monitor(.media, "AIOStreams health (local)", .local),
            Monitor(.media, "AIOStreams (public)", .external),
            Monitor(.media, "Container: aiostreams", .component),
        ]
        case .proxy: [
            Monitor(.media, "MediaFlow internal", .local),
            Monitor(.media, "MediaFlow proxy (public)", .external),
            Monitor(.media, "Container: mediaflow", .component),
            Monitor(.media, "Container: mediaflow-caddy", .component),
        ]
        case .metadata: [
            Monitor(.media, "AIOMetadata health (local)", .local),
            Monitor(.media, "AIOMetadata (public)", .external),
            Monitor(.media, "Container: aiometadata", .component),
            Monitor(.media, "Container: aiometadata_redis", .component),
        ]
        case .assistant: [
            Monitor(.homeAutomation, "Home Assistant", .service),
            Monitor(.homeAutomation, "Container: homeassistant", .component),
        ]
        case .homeKit: [
            Monitor(.homeAutomation, "HomeKit Bridge TCP 21064", .service),
            Monitor(.homeAutomation, "HomeKit Dyson Heat TCP 21066", .component),
            Monitor(.homeAutomation, "HomeKit Living Room TV TCP 21067", .component),
        ]
        case .matter: [
            Monitor(.homeAutomation, "Matter Server TCP 5580", .service),
            Monitor(.homeAutomation, "Container: matter-server", .component),
        ]
        case .rustDesk: [
            Monitor(.remoteHelp, "RustDesk ID server TCP 21116", .service),
            Monitor(.remoteHelp, "RustDesk relay TCP 21117", .service),
            Monitor(.remoteHelp, "Container: rustdesk-hbbs-1", .component),
            Monitor(.remoteHelp, "Container: rustdesk-hbbr-1", .component),
        ]
        case .netdata, .kuma, .site, .letters: []
        }
    }
}
