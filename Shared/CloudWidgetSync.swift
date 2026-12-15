import CryptoKit
import Foundation
import UIKit

public struct CloudSyncSnapshot: Codable {
    public let updatedAt: Date
    public let settings: WidgetSettings
    public let words: [VocabWord]
}

private struct NtfyMessageLine: Decodable {
    let event: String?
    let time: Int?
    let message: String?
}

/// Zero-entitlement automatic relay between Main App and Widget Extension.
/// Derives a private 128-bit SHA-256 topic from UIDevice.current.identifierForVendor,
/// which Apple guarantees is identical between an App and its embedded Widget Extension
/// on the same device—even when sideloaded with a Free Apple ID (Sideloadly) where
/// App Groups and Keychain Sharing are stripped.
public final class CloudWidgetSync {
    public static let shared = CloudWidgetSync()

    private let maxEncodedByteLimit = 3600
    private let lastSyncSuccessKey = "vocab_cloud_sync_ok_v3"
    private let lastSyncDateKey = "vocab_cloud_sync_date_v3"
    private let cachedTopicKey = "vocab_cloud_topic_v3"

    private let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 6
        config.timeoutIntervalForResource = 8
        config.waitsForConnectivity = false
        return URLSession(configuration: config)
    }()

    private let encoder: JSONEncoder = {
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        return enc
    }()

    private let decoder: JSONDecoder = {
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        return dec
    }()

    private init() {}

    public var hasSyncedSuccessfully: Bool {
        UserDefaults.standard.bool(forKey: lastSyncSuccessKey)
    }

    public var lastSyncedAt: Date? {
        UserDefaults.standard.object(forKey: lastSyncDateKey) as? Date
    }

    /// Computes a deterministic private topic shared identically by both App and Widget Extension on this device.
    public func resolveDeviceTopic() async -> String? {
        let vendorID: String? = await MainActor.run {
            UIDevice.current.identifierForVendor?.uuidString
        }
        guard let vid = vendorID, !vid.isEmpty else {
            return UserDefaults.standard.string(forKey: cachedTopicKey)
        }

        let team = AppGroupHelper.provisioningInfo.teamID ?? "personal"
        let rawSeed = "\(vid)::\(team)::vocabwidget-relay-v3"
        let digest = SHA256.hash(data: Data(rawSeed.utf8))
        let hex = digest.map { String(format: "%02x", $0) }.joined()
        let topic = "vw3-\(hex.prefix(32))"
        UserDefaults.standard.set(topic, forKey: cachedTopicKey)
        return topic
    }

    /// Pushes the active Widget settings + top active filtered words (LZFSE compressed + Base64)
    /// so the Widget Extension always receives fresh data even without App Group entitlements.
    @discardableResult
    public func pushSnapshot(settings: WidgetSettings, activeWords: [VocabWord]) async -> Bool {
        guard let topic = await resolveDeviceTopic(),
              let url = URL(string: "https://ntfy.sh/\(topic)") else {
            return false
        }

        guard let encodedPayload = buildCompactPayload(settings: settings, words: activeWords) else {
            return false
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("text/plain; charset=utf-8", forHTTPHeaderField: "Content-Type")
        request.setValue("yes", forHTTPHeaderField: "Cache")
        request.httpBody = encodedPayload

        do {
            let (_, response) = try await session.data(for: request)
            if let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) {
                UserDefaults.standard.set(true, forKey: lastSyncSuccessKey)
                UserDefaults.standard.set(Date(), forKey: lastSyncDateKey)
                return true
            }
        } catch {
            return false
        }
        return false
    }

    /// Pulls the latest snapshot from the device's private relay topic.
    public func pullLatestSnapshot() async -> CloudSyncSnapshot? {
        guard let topic = await resolveDeviceTopic(),
              let url = URL(string: "https://ntfy.sh/\(topic)/json?poll=1&since=all") else {
            return nil
        }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData

        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse,
                  (200...299).contains(http.statusCode),
                  let text = String(data: data, encoding: .utf8) else {
                return nil
            }

            let lines = text.components(separatedBy: .newlines).reversed()
            for line in lines {
                let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmed.isEmpty,
                      let lineData = trimmed.data(using: .utf8),
                      let msg = try? JSONDecoder().decode(NtfyMessageLine.self, from: lineData),
                      msg.event == "message",
                      let body = msg.message,
                      let snapshot = decodeCompactPayload(body) else {
                    continue
                }
                UserDefaults.standard.set(true, forKey: lastSyncSuccessKey)
                UserDefaults.standard.set(Date(), forKey: lastSyncDateKey)
                return snapshot
            }
        } catch {
            return nil
        }
        return nil
    }

    // MARK: - Compact LZFSE + Base64 Payload (guaranteed < 3.6 KB)

    private func buildCompactPayload(settings: WidgetSettings, words: [VocabWord]) -> Data? {
        // Put the currently pinned word first so slot 0 always matches immediately
        var ordered: [VocabWord] = []
        if let pinnedID = settings.currentWordID,
           let pinned = words.first(where: { $0.id == pinnedID }) {
            ordered.append(pinned)
            ordered.append(contentsOf: words.filter { $0.id != pinnedID })
        } else {
            ordered = words
        }

        for limit in [40, 28, 18, 12, 6, 3] {
            let slice = Array(ordered.prefix(limit))
            let snapshot = CloudSyncSnapshot(updatedAt: Date(), settings: settings, words: slice)
            guard let jsonData = try? encoder.encode(snapshot) else { continue }
            let compressed = (try? (jsonData as NSData).compressed(using: .lzfse) as Data) ?? jsonData
            let b64 = "VW3:" + compressed.base64EncodedString()
            if b64.utf8.count <= maxEncodedByteLimit {
                return Data(b64.utf8)
            }
        }
        return nil
    }

    private func decodeCompactPayload(_ body: String) -> CloudSyncSnapshot? {
        guard body.hasPrefix("VW3:") else { return nil }
        let b64Part = String(body.dropFirst(4))
        guard let compressed = Data(base64Encoded: b64Part) else { return nil }

        if let decompressed = try? (compressed as NSData).decompressed(using: .lzfse) as Data,
           let snapshot = try? decoder.decode(CloudSyncSnapshot.self, from: decompressed) {
            return snapshot
        }
        if let snapshot = try? decoder.decode(CloudSyncSnapshot.self, from: compressed) {
            return snapshot
        }
        return nil
    }
}
