import Foundation

enum MCPConfigGenerator {
    static let tempDir = "/tmp/mymux-mcp"

    static func generateConfig(for console: Console) throws -> String {
        try FileManager.default.createDirectory(
            atPath: tempDir,
            withIntermediateDirectories: true
        )

        let resourcesPath = Bundle.main.resourcePath ?? "."
        let serverPath = "\(resourcesPath)/mymux-mcp-server.mjs"

        let config: [String: Any] = [
            "mcpServers": [
                "mymux": [
                    "command": "node",
                    "args": [serverPath],
                    "env": [
                        "MYMUX_TERMINAL_ID": console.id.uuidString,
                        "MYMUX_SOCKET_PATH": "/tmp/mymux-ipc.sock"
                    ]
                ]
            ]
        ]

        let data = try JSONSerialization.data(withJSONObject: config, options: .prettyPrinted)
        let path = "\(tempDir)/mcp-\(console.id.uuidString).json"
        try data.write(to: URL(fileURLWithPath: path))
        return path
    }

    static func clearTempConfigs() {
        try? FileManager.default.removeItem(atPath: tempDir)
    }
}
