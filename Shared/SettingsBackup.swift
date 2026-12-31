import Foundation

// Explicit allowlist: local paths, directory scope and security-scoped bookmarks stay on this Mac.
struct SettingsBackup: Codable {
    let version: Int
    let exportedAt: Date
    let layouts: [String: Layout]
    let applications: [LaunchApp]
    let templates: [FileTemplate]
    let terminalID: String

    init(_ settings: MenuSettings) {
        version = 2
        exportedAt = .now
        layouts = settings.layouts
        applications = settings.applications
        templates = settings.templates
        terminalID = settings.terminalID
    }

    func encoded() throws -> Data {
        // A rollback snapshot must satisfy the same rules as a future import.
        try validateContents()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(self)
    }

    // The envelope can add a timestamp and version to an otherwise full settings payload.
    private static let limit = MenuStore.sizeLimit + 4096

    static func read(_ url: URL) throws -> Self {
        guard url.isFileURL, try url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else {
            throw LeafError("请选择 Dextra 导出的 JSON 文件。")
        }
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        return try decode(file.read(upToCount: limit + 1) ?? Data())
    }

    static func decode(_ data: Data) throws -> Self {
        guard data.count <= limit else { throw LeafError("备份过大，请选择 Dextra 导出的 JSON 文件。") }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let backup: Self
        do { backup = try decoder.decode(Self.self, from: data) }
        catch { throw LeafError("此文件不是有效的 Dextra 备份，或内容已损坏。") }
        guard (1...2).contains(backup.version) else { throw LeafError("暂不支持这个版本的备份。") }
        return backup
    }

    private func validateContents() throws {
        guard LaunchApp.terminals.contains(where: { $0.id == terminalID }) else {
            throw LeafError("备份中的默认终端不受支持。")
        }
        for app in applications {
            guard app.files || app.folders, app.id.wholeMatch(of: /[A-Za-z0-9_.-]+/) != nil,
                  app.id != "com.Dextra", app.id != "com.Dextra.Finder",
                  !app.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  app.name.rangeOfCharacter(from: .controlCharacters) == nil else {
                throw LeafError("备份包含无效的应用名称、标识或文件规则。")
            }
        }
        for template in templates { try template.validate() }
    }

    func applying(to local: MenuSettings) throws -> MenuSettings {
        try validateContents()
        var result = local
        result.templates = templates
        result.layouts = layouts
        result.completeLayouts()
        if version == 1 { result.upgradeV1Layouts() }
        result.applications = applications
        result.terminalID = terminalID
        _ = try MenuStore.encoded(result)
        return result
    }
}
