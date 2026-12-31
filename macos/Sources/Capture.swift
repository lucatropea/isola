import AppKit
import ImageIO
import UniformTypeIdentifiers

struct Shot {
    let data: Data
    let type: String
    let preview: NSImage
}

/// Ritaglio di un pezzo di schermo con il mirino di macOS.
enum Capture {
    static var allowed: Bool { CGPreflightScreenCaptureAccess() }

    static func request() {
        _ = CGRequestScreenCaptureAccess()
    }

    static func openSettings() {
        let address = "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture"
        if let url = URL(string: address) { NSWorkspace.shared.open(url) }
    }

    /// `nil` se si annulla con Esc.
    static func selection() async -> Shot? {
        let file = FileManager.default.temporaryDirectory
            .appendingPathComponent("isola-\(UUID().uuidString).png")
        defer { try? FileManager.default.removeItem(at: file) }
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
            process.arguments = ["-i", "-x", "-t", "png", file.path]
            process.terminationHandler = { _ in continuation.resume() }
            do {
                try process.run()
            } catch {
                continuation.resume()
            }
        }
        guard let data = try? Data(contentsOf: file) else { return nil }
        return shrink(data)
    }

    /// Rimpicciolisce i ritagli grandi: partono e vengono letti prima.
    static func shrink(_ data: Data, maxSide: Int = 1568, maxBytes: Int = 3_500_000) -> Shot? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                  kCGImageSourceCreateThumbnailFromImageAlways: true,
                  kCGImageSourceThumbnailMaxPixelSize: maxSide,
              ] as CFDictionary),
              var output = encode(image, as: .png)
        else { return nil }
        var type = "image/png"
        if output.count > maxBytes, let smaller = encode(image, as: .jpeg) {
            output = smaller
            type = "image/jpeg"
        }
        let preview = NSImage(cgImage: image, size: NSSize(width: image.width, height: image.height))
        return Shot(data: output, type: type, preview: preview)
    }

    private static func encode(_ image: CGImage, as type: UTType) -> Data? {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil)
        else { return nil }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.85] as CFDictionary)
        return CGImageDestinationFinalize(destination) ? data as Data : nil
    }
}
