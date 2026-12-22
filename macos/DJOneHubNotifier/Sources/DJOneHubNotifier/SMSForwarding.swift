import Combine
import CryptoKit
import Foundation

enum SMSRecipientNumber {
    static func normalized(_ raw: String) -> String? {
        let phone = raw.trimmingCharacters(in: .whitespacesAndNewlines).filter { !" ()-.".contains($0) }
        let digits = phone.hasPrefix("+") ? phone.dropFirst() : phone[...]
        guard (7...15).contains(digits.count),
              digits.utf8.allSatisfy({ (48...57).contains($0) }) else { return nil }
        return phone
    }
}

enum SMSForwardingChannel: String, CaseIterable, Codable, Identifiable {
    case moduleSMS
    case iMessage

    var id: Self { self }
    var title: String { self == .moduleSMS ? "模块短信" : "iMessage" }
    var sender: String { self == .moduleSMS ? "大疆 4G 模块内的 SIM 卡" : "Mac「信息」的 iMessage 发件地址" }
    var testMessage: String {
        self == .moduleSMS ? "这是一条大疆 4G 模块的短信转发测试。" : "这是一条 DJOneHub iMessage 转发测试。"
    }

    func normalizedRecipient(_ raw: String) -> String? {
        if self == .moduleSMS { return SMSRecipientNumber.normalized(raw) }
        let email = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = email.split(separator: "@", omittingEmptySubsequences: false)
        guard parts.count == 2, !parts[0].isEmpty, parts[1].contains("."),
              email.utf8.count <= 254, email.utf8.allSatisfy({ (33...126).contains($0) }) else { return nil }
        return email
    }
}

@MainActor
final class SMSForwarding: ObservableObject {
    private struct Rule: Codable {
        var recipient = ""
        var channel: SMSForwardingChannel?
        var startsAt: Date?
        var attempted = Set<String>()
    }

    @Published private var rule: Rule
    @Published private(set) var busy = false
    @Published private(set) var awaitingReceipt = false
    @Published private(set) var status = ""

    private let defaults: UserDefaults
    private let storageKey = "moduleSMSForwardingRule"
    private let sendIMessage: @Sendable (String, String) async throws -> Void
    static let forwardingMarker = "[DJOneHub 4G SMS]"

    var recipient: String { rule.recipient }
    var channel: SMSForwardingChannel { rule.channel ?? .moduleSMS }
    var enabled: Bool { rule.startsAt != nil }

    init(defaults: UserDefaults = .standard,
         sendIMessage: @escaping @Sendable (String, String) async throws -> Void = { body, address in
             try await IMessageForwardingSender.send(body, to: address)
         }) {
        self.defaults = defaults
        self.sendIMessage = sendIMessage
        rule = defaults.data(forKey: storageKey)
            .flatMap { try? JSONDecoder().decode(Rule.self, from: $0) } ?? Rule()
    }

    func selectRecipient(_ address: String, channel newChannel: SMSForwardingChannel) {
        guard !busy, !enabled, let address = newChannel.normalizedRecipient(address),
              address != recipient || newChannel != channel else { return }
        rule = Rule(recipient: address, channel: newChannel)
        saveRule()
        awaitingReceipt = false
        status = ""
    }

    func sendTest(using api: DJOneHubAPI) async {
        guard !busy, !recipient.isEmpty else { return }
        busy = true
        awaitingReceipt = false
        defer { busy = false }
        do {
            try await send(channel.testMessage, to: recipient, channel: channel, using: api)
            awaitingReceipt = true
            status = "已交给\(channel.title)通道发送。请确认收件人实际收到。"
        } catch {
            status = "测试消息发送失败。\(error.localizedDescription)"
        }
    }

    func enableAfterReceipt(using api: DJOneHubAPI) async {
        guard !busy, awaitingReceipt, !recipient.isEmpty else { return }
        busy = true
        defer { busy = false }
        do {
            let currentMessages = try await api.messages()
            rule.startsAt = Date()
            rule.attempted = Set(currentMessages.map(Self.fingerprint))
            saveRule()
            awaitingReceipt = false
            status = "自动转发已开启。只会转发之后收到的短信。"
        } catch {
            status = "暂时无法读取模块短信，自动转发尚未开启。"
        }
    }

    func disable() {
        rule.startsAt = nil
        rule.attempted.removeAll()
        saveRule()
        awaitingReceipt = false
        status = "自动转发已关闭。"
    }

    func receive(_ messages: [SMSMessage], using api: DJOneHubAPI) {
        guard !busy, let activation = rule.startsAt, !recipient.isEmpty else { return }
        let pending = messages
            .filter { message in
                let body = message.content.trimmingCharacters(in: .whitespacesAndNewlines)
                return message.timestamp >= activation && !body.isEmpty
                    && !SMSForwardingChannel.allCases.contains { $0.testMessage == body }
                    && !body.hasPrefix(Self.forwardingMarker)
                    && !rule.attempted.contains(Self.fingerprint(message))
            }
            .sorted { $0.timestamp < $1.timestamp }
        guard !pending.isEmpty else { return }
        let address = recipient
        let selectedChannel = channel
        busy = true
        Task {
            defer { busy = false }
            for message in pending {
                guard rule.startsAt == activation, recipient == address, channel == selectedChannel else { return }
                guard rule.attempted.insert(Self.fingerprint(message)).inserted else { continue }
                // A timed-out SMS submission may have gone through. Never retry it automatically.
                saveRule()
                do {
                    try await send("\(Self.forwardingMarker)\nFrom: \(message.sender)\n\(message.content)", to: address, channel: selectedChannel, using: api)
                    if rule.startsAt == activation { status = "最近一条短信已交给\(selectedChannel.title)通道发送。" }
                } catch {
                    if rule.startsAt == activation {
                        disable()
                        status = "自动转发已暂停。\(error.localizedDescription)"
                    }
                    return
                }
            }
        }
    }

    private func send(_ message: String, to address: String, channel: SMSForwardingChannel, using api: DJOneHubAPI) async throws {
        switch channel {
        case .moduleSMS:
            let result = try await api.sendSMS(to: address, message: message, timeout: 240)
            guard result.sent else { throw APIError.invalidResponse }
        case .iMessage:
            try await sendIMessage(message, address)
        }
    }

    private func saveRule() {
        if let data = try? JSONEncoder().encode(rule) {
            defaults.set(data, forKey: storageKey)
        }
    }

    private static func fingerprint(_ message: SMSMessage) -> String {
        SHA256.hash(data: Data(message.identity.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}
