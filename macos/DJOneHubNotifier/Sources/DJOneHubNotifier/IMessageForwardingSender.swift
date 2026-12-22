import Foundation

enum IMessageForwardingSender {
    private struct Payload: Encodable {
        let address: String
        let body: String
    }

    private struct SendError: LocalizedError {
        let errorDescription: String?
    }

    private static let script = """
    use framework "Foundation"
    use scripting additions
    on run argv
        set inputData to current application's NSData's dataWithContentsOfFile:(item 1 of argv)
        set payload to current application's NSJSONSerialization's JSONObjectWithData:inputData options:0 |error|:(missing value)
        set addressText to (payload's objectForKey:"address") as text
        set bodyText to (payload's objectForKey:"body") as text
        with timeout of 20 seconds
            tell application "/System/Applications/Messages.app"
                set imAccount to first account whose service type is iMessage and enabled is true
                send bodyText to participant addressText of imAccount
            end tell
        end timeout
    end run
    """

    static func send(_ message: String, to address: String) async throws {
        try await Task.detached(priority: .utility) {
            let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
            defer { try? FileManager.default.removeItem(at: directory) }
            let input = directory.appendingPathComponent("message.json")
            try JSONEncoder().encode(Payload(address: address, body: message)).write(to: input)

            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            process.arguments = ["-e", script, "--", input.path]
            let errors = Pipe()
            process.standardError = errors
            process.standardOutput = FileHandle.nullDevice
            try process.run()
            let diagnostics = errors.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            guard process.terminationStatus == 0 else {
                let details = String(decoding: diagnostics, as: UTF8.self)
                if details.contains("-1743") {
                    throw SendError(errorDescription: "请在「系统设置 → 隐私与安全性 → 自动化」允许 DJOneHub 控制「信息」，然后再试。")
                }
                throw SendError(errorDescription: "「信息」未接受发送请求。请确认 Mac 已登录 iMessage，并且该邮箱可以接收 iMessage。")
            }
        }.value
    }
}
