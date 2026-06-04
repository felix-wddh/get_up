import Foundation

struct NFCDeepLink: Equatable {
    let tagID: String
    let url: URL
}

enum NFCTagResolutionAction: String, Codable, Equatable {
    case openHome = "open_home"
    case dismissAlarm = "dismiss_alarm"
    case setupTag = "setup_tag"
}

enum NFCTagResolutionStatus: String, Codable, Equatable {
    case active
    case inactive
    case unknown
    case alreadyUsed = "already_used"
    case wrongContext = "wrong_context"
}

struct NFCTagResolution: Codable, Equatable {
    let tagID: String
    let status: NFCTagResolutionStatus
    let action: NFCTagResolutionAction
    let alarmID: String?
    let message: String?
}

enum NFCDeepLinkError: LocalizedError, Equatable {
    case unsupportedURL
    case invalidTagID
    case backendNotConfigured
    case unknownTag
    case inactiveTag
    case alreadyUsed
    case wrongContext
    case network(String)
    case server(String)

    var errorDescription: String? {
        switch self {
        case .unsupportedURL:
            return "This is not a GetUp NFC tag."
        case .invalidTagID:
            return "This tag is not formatted correctly."
        case .backendNotConfigured:
            return "Tag validation is not configured yet."
        case .unknownTag:
            return "This tag is not registered with GetUp."
        case .inactiveTag:
            return "This tag has been deactivated."
        case .alreadyUsed:
            return "This tag was already scanned."
        case .wrongContext:
            return "This tag is not connected to the current alarm."
        case .network(let message):
            return message
        case .server(let message):
            return message
        }
    }
}

enum NFCDeepLinkResolutionState: Equatable {
    case idle
    case resolving(NFCDeepLink)
    case resolved(NFCTagResolution)
    case failed(NFCDeepLinkError)
}

@MainActor
final class NFCDeepLinkService: ObservableObject {
    static let shared = NFCDeepLinkService()

    nonisolated static let productionDomain = "getupapp.de"
    nonisolated static let customScheme = "getup"

    @Published private(set) var state: NFCDeepLinkResolutionState = .idle

    var isPresenting: Bool {
        switch state {
        case .idle: return false
        case .resolving, .resolved, .failed: return true
        }
    }

    private let urlSession: URLSession
    private let userDefaults: UserDefaults

    private init(
        urlSession: URLSession = .shared,
        userDefaults: UserDefaults = .standard
    ) {
        self.urlSession = urlSession
        self.userDefaults = userDefaults
    }

    func handle(url: URL) {
        guard let link = Self.parse(url) else {
            print("⚠️ Ignored non-GetUp NFC URL: \(url.redactedForNFCLog)")
            return
        }

        state = .resolving(link)
        print("🏷️ Resolving NFC tag \(link.tagID.redactedTagID) from \(url.redactedForNFCLog)")

        Task {
            do {
                let resolution = try await resolve(link)
                state = .resolved(resolution)
                print("✅ NFC tag resolved: \(resolution.status.rawValue), action: \(resolution.action.rawValue)")
            } catch let error as NFCDeepLinkError {
                state = .failed(error)
                print("❌ NFC tag resolution failed: \(error.localizedDescription)")
            } catch {
                let wrapped = NFCDeepLinkError.network("Could not validate this tag. Check your connection and try again.")
                state = .failed(wrapped)
                print("❌ NFC tag resolution failed: \(error.localizedDescription)")
            }
        }
    }

    func dismiss() {
        state = .idle
    }

    nonisolated static func parse(_ url: URL) -> NFCDeepLink? {
        guard let scheme = url.scheme?.lowercased() else { return nil }

        let tagID: String?
        if scheme == "https" {
            let host = url.host?.lowercased()
            guard host == productionDomain || host == "www.\(productionDomain)" else { return nil }
            let components = url.pathComponents.filter { $0 != "/" }
            guard components.count >= 2, components[0] == "nfc" else { return nil }
            tagID = components[1]
        } else if scheme == customScheme {
            if url.host?.lowercased() == "nfc" {
                tagID = url.pathComponents.filter { $0 != "/" }.first
                    ?? URLComponents(url: url, resolvingAgainstBaseURL: false)?
                    .queryItems?
                    .first(where: { $0.name == "tag_id" })?
                    .value
            } else {
                tagID = URLComponents(url: url, resolvingAgainstBaseURL: false)?
                    .queryItems?
                    .first(where: { $0.name == "tag_id" })?
                    .value
            }
        } else {
            return nil
        }

        guard let tagID, Self.isValidTagID(tagID) else { return nil }
        return NFCDeepLink(tagID: tagID, url: url)
    }

    nonisolated static func payloadURL(tagID: String, domain: String = productionDomain) -> URL? {
        guard isValidTagID(tagID) else { return nil }
        return URL(string: "https://\(domain)/nfc/\(tagID)")
    }

    nonisolated static func isValidTagID(_ value: String) -> Bool {
        guard (6...96).contains(value.count) else { return false }
        return value.allSatisfy { character in
            character.isLetter || character.isNumber || character == "-" || character == "_"
        }
    }

    private func resolve(_ link: NFCDeepLink) async throws -> NFCTagResolution {
        if let baseURL = configuredAPIBaseURL {
            return try await resolveRemotely(link, apiBaseURL: baseURL)
        }

        return try resolveLocallyForMVP(link)
    }

    private var configuredAPIBaseURL: URL? {
        guard let value = Bundle.main.object(forInfoDictionaryKey: "GETUP_NFC_API_BASE_URL") as? String,
              !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }
        return URL(string: value)
    }

    private func resolveRemotely(_ link: NFCDeepLink, apiBaseURL: URL) async throws -> NFCTagResolution {
        let endpoint = apiBaseURL
            .appendingPathComponent("nfc")
            .appendingPathComponent("tags")
            .appendingPathComponent(link.tagID)
            .appendingPathComponent("resolve")

        var request = URLRequest(url: endpoint)
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.timeoutInterval = 8

        let (data, response): (Data, URLResponse)
        do {
            (data, response) = try await urlSession.data(for: request)
        } catch {
            throw NFCDeepLinkError.network("Could not reach GetUp. Check your connection and try again.")
        }

        guard let httpResponse = response as? HTTPURLResponse else {
            throw NFCDeepLinkError.network("GetUp returned an invalid response.")
        }

        switch httpResponse.statusCode {
        case 200:
            let decoded = try JSONDecoder().decode(NFCTagResolution.self, from: data)
            try validate(decoded)
            return decoded
        case 404:
            throw NFCDeepLinkError.unknownTag
        case 409:
            throw NFCDeepLinkError.wrongContext
        case 410:
            throw NFCDeepLinkError.inactiveTag
        case 423:
            throw NFCDeepLinkError.alreadyUsed
        default:
            throw NFCDeepLinkError.server("GetUp could not validate this tag right now.")
        }
    }

    private func resolveLocallyForMVP(_ link: NFCDeepLink) throws -> NFCTagResolution {
        let tagID = link.tagID

        if tagID.hasPrefix("unknown-") {
            throw NFCDeepLinkError.unknownTag
        }
        if tagID.hasPrefix("inactive-") || tagID.hasPrefix("revoked-") {
            throw NFCDeepLinkError.inactiveTag
        }
        if tagID.hasPrefix("wrong-context-") {
            throw NFCDeepLinkError.wrongContext
        }

        if isRepeatScan(tagID: tagID, interval: 2) {
            throw NFCDeepLinkError.alreadyUsed
        }

        guard tagID.hasPrefix("getup-demo-") || tagID.hasPrefix("local-") else {
            throw NFCDeepLinkError.backendNotConfigured
        }

        recordScan(tagID: tagID)
        return NFCTagResolution(
            tagID: tagID,
            status: .active,
            action: .openHome,
            alarmID: nil,
            message: "This test tag is active."
        )
    }

    private func validate(_ resolution: NFCTagResolution) throws {
        switch resolution.status {
        case .active:
            return
        case .inactive:
            throw NFCDeepLinkError.inactiveTag
        case .unknown:
            throw NFCDeepLinkError.unknownTag
        case .alreadyUsed:
            throw NFCDeepLinkError.alreadyUsed
        case .wrongContext:
            throw NFCDeepLinkError.wrongContext
        }
    }

    private func isRepeatScan(tagID: String, interval: TimeInterval) -> Bool {
        let key = recentScanKey(tagID: tagID)
        let previous = userDefaults.double(forKey: key)
        guard previous > 0 else { return false }
        return Date().timeIntervalSince1970 - previous < interval
    }

    private func recordScan(tagID: String) {
        userDefaults.set(Date().timeIntervalSince1970, forKey: recentScanKey(tagID: tagID))
    }

    private func recentScanKey(tagID: String) -> String {
        "nfcRecentScan.\(tagID)"
    }
}

extension String {
    var redactedTagID: String {
        guard count > 8 else { return self }
        return "\(prefix(8))..."
    }
}

private extension URL {
    var redactedForNFCLog: String {
        guard let link = NFCDeepLinkService.parse(self) else {
            return "\(scheme ?? "unknown")://\(host ?? "unknown")"
        }
        return "\(scheme ?? "unknown")://\(host ?? "nfc")/nfc/\(link.tagID.redactedTagID)"
    }
}
