import AppKit
import ImageIO
import UniformTypeIdentifiers

struct ClipboardFile {
    let drafts: [Draft]
    private let changeCount: Int

    @MainActor
    static func read(_ board: NSPasteboard) async throws -> Self {
        let count = board.changeCount
        let files: [NSPasteboard.PasteboardType] = [.fileURL, .init("NSFilenamesPboardType"), .init("com.apple.pasteboard.promised-file-url")]
        guard board.availableType(from: files) == nil,
              board.string(forType: .URL)?.lowercased().hasPrefix("file:") != true else {
            throw LeafError("剪贴板里是文件。请直接在访达中粘贴。")
        }
        guard board.pasteboardItems?.count == 1 else {
            throw LeafError("请先复制一段文字或一张截图。")
        }
        let drafts: [Draft]
        if let type = board.availableType(from: [.png, .tiff]) {
            guard let data = board.data(forType: type), data.count <= 32 * 1024 * 1024 else {
                throw LeafError("无法读取图片，或原图超过 32 MB。")
            }
            let png = try await Task.detached(priority: .userInitiated) { try encodePNG(data) }.value
            drafts = [Draft(filename: String(localized: "剪贴板") + ".png", content: "", png: png)]
        } else if let text = board.string(forType: .string), !text.isEmpty {
            guard text.utf8.count <= 8 * 1024 * 1024 else { throw LeafError("剪贴板文字超过 8 MB。") }
            drafts = ["txt", "md"].map { Draft(filename: String(localized: "剪贴板") + "." + $0, content: text) }
        } else {
            throw LeafError("未读到文字或图片。请检查粘贴权限，或复制文字、截图后重试。")
        }
        let result = Self(drafts: drafts, changeCount: count)
        try result.check(board)
        return result
    }

    @MainActor func check(_ board: NSPasteboard) throws {
        guard board.changeCount == changeCount else {
            throw LeafError("剪贴板内容已改变，未创建文件。请重新选择「从剪贴板新建」。")
        }
    }

    private static func encodePNG(_ data: Data) throws -> Data {
        let error = LeafError("图片不完整，或超过 2,400 万像素、64 MB 的输出限制。")
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let type = CGImageSourceGetType(source) as String?,
              [UTType.png.identifier, UTType.tiff.identifier].contains(type),
              let info = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let w = info[kCGImagePropertyPixelWidth] as? Int,
              let h = info[kCGImagePropertyPixelHeight] as? Int,
              w > 0, h > 0, w <= 24_000_000 / h,
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
              CGImageSourceGetStatusAtIndex(source, 0) == .statusComplete else { throw error }
        let bytes = NSMutableData()
        guard let output = CGImageDestinationCreateWithData(bytes, UTType.png.identifier as CFString, 1, nil) else {
            throw error
        }
        CGImageDestinationAddImage(output, image, nil)
        guard CGImageDestinationFinalize(output), bytes.length <= 64 * 1024 * 1024 else { throw error }
        return bytes as Data
    }
}
