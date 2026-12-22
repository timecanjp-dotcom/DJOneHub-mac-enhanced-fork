import SwiftUI

struct SMSForwardingSheet: View {
    @EnvironmentObject private var forwarding: SMSForwarding
    @Environment(\.dismiss) private var dismiss
    @State private var address = ""
    @State private var channel = SMSForwardingChannel.moduleSMS
    let api: DJOneHubAPI

    private var validatedAddress: String? { channel.normalizedRecipient(address) }
    private var matchesTest: Bool { channel == forwarding.channel && validatedAddress == forwarding.recipient }

    private var message: String {
        if matchesTest {
            if forwarding.awaitingReceipt {
                return "已向\(channel.title)通道提交测试。请确认收件人收到，并核对发件地址。"
            }
            if !forwarding.status.isEmpty { return forwarding.status }
        }
        return "启用后只转发模块新收到的短信。"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("短信自动转发").font(.title2.bold())
            Form {
                Picker("发送方式", selection: $channel) {
                    ForEach(SMSForwardingChannel.allCases) { route in
                        Text(route.title).tag(route)
                    }
                }
                .disabled(forwarding.enabled || forwarding.busy)
                LabeledContent("发件人") {
                    Text(channel.sender)
                        .foregroundStyle(.secondary)
                }
                TextField(
                    channel == .moduleSMS ? "收件号码" : "收件邮箱",
                    text: $address,
                    prompt: Text(channel == .moduleSMS ? "手机号，可带国家区号" : "可接收 iMessage 的 Apple 账户邮箱")
                )
                    .disabled(forwarding.enabled || forwarding.busy)
            }
            Text(message)
                .font(.callout).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Button("发送测试") {
                    guard let validatedAddress else { return }
                    forwarding.selectRecipient(validatedAddress, channel: channel)
                    Task { await forwarding.sendTest(using: api) }
                }
                .disabled(validatedAddress == nil || forwarding.busy || forwarding.enabled)
                Spacer()
                if forwarding.busy { ProgressView().controlSize(.small) }
                Button("关闭") { dismiss() }.keyboardShortcut(.cancelAction)
                if forwarding.enabled {
                    Button("停用转发") { forwarding.disable() }
                } else {
                    Button("确认收到并启用") { Task { await forwarding.enableAfterReceipt(using: api) } }
                        .buttonStyle(.borderedProminent)
                        .disabled(!forwarding.awaitingReceipt || forwarding.busy || !matchesTest)
                }
            }
        }
        .padding(20)
        .frame(width: 440)
        .onAppear {
            channel = forwarding.channel
            address = forwarding.recipient
        }
    }
}
