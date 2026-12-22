import SwiftUI

struct APNSettings: Codable, Equatable, Sendable {
    var apn = ""
    var `protocol` = "IPV4V6"
    var username = ""
    var password = ""
    var auth = 0
}

struct APNSettingsSheet: View {
    let api: DJOneHubAPI

    @Environment(\.dismiss) private var dismiss
    @State private var saved: APNSettings?
    @State private var draft = APNSettings()
    @State private var busy = false
    @State private var status = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("APN 设置").font(.title2.bold())
            Form {
                TextField("APN", text: $draft.apn)
                TextField("用户名", text: $draft.username)
                SecureField("密码", text: $draft.password)
                Picker("验证类型", selection: $draft.auth) {
                    Text("无").tag(0)
                    Text("PAP").tag(1)
                    Text("CHAP").tag(2)
                    Text("PAP 或 CHAP").tag(3)
                }
                Picker("APN 协议", selection: $draft.protocol) {
                    Text("IPv4").tag("IP")
                    Text("IPv6").tag("IPV6")
                    Text("IPv4 / IPv6").tag("IPV4V6")
                }
            }
            .disabled(busy || saved == nil)
            if !status.isEmpty {
                Text(status).font(.callout).foregroundStyle(.secondary)
            }
            HStack {
                Button("重新读取") { Task { await load() } }.disabled(busy)
                Spacer()
                if busy { ProgressView().controlSize(.small) }
                Button("关闭") { dismiss() }.keyboardShortcut(.cancelAction).disabled(busy)
                Button("保存") { Task { await save() } }
                    .keyboardShortcut(.defaultAction)
                    .disabled(busy || saved == nil || draft == saved || draft.apn.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 440)
        .task { await load() }
    }

    private func load() async {
        busy = true
        defer { busy = false }
        do {
            let settings = try await api.apnSettings()
            draft = settings
            saved = settings
            status = ""
        } catch {
            saved = nil
            status = error.localizedDescription
        }
    }

    private func save() async {
        busy = true
        defer { busy = false }
        draft.apn = draft.apn.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            let settings = try await api.saveAPNSettings(draft)
            draft = settings
            saved = settings
            status = "已保存到模块。新设置在下次建立数据连接时生效。"
        } catch {
            saved = nil
            status = error.localizedDescription
        }
    }
}
