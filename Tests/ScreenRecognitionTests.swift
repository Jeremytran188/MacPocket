import AppKit
import CoreImage

// Exercise Vision and clipboard polling without screen access or system clipboard writes.
@main
enum ScreenRecognitionTests {
    private static func sample(text: String = "", code: String? = nil) -> Data {
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 900, pixelsHigh: 420,
                                      bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                      isPlanar: false, colorSpaceName: .deviceRGB,
                                      bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        let context = NSGraphicsContext(bitmapImageRep: bitmap)!
        NSGraphicsContext.current = context
        NSColor.white.setFill()
        NSRect(x: 0, y: 0, width: 900, height: 420).fill()
        (text as NSString).draw(at: NSPoint(x: 40, y: 180), withAttributes: [
            .font: NSFont.systemFont(ofSize: 52), .foregroundColor: NSColor.black
        ])
        if let code {
            let filter = CIFilter(name: "CIQRCodeGenerator")!
            filter.setValue(Data(code.utf8), forKey: "inputMessage")
            let image = filter.outputImage!.transformed(by: CGAffineTransform(scaleX: 8, y: 8))
            let qr = CIContext().createCGImage(image, from: image.extent)!
            context.cgContext.draw(qr, in: image.extent.offsetBy(dx: 500, dy: 60))
        }
        NSGraphicsContext.restoreGraphicsState()
        return bitmap.representation(using: .png, properties: [:])!
    }

    @MainActor
    private static func checkClipboard() {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let image = sample(text: "Hello World")
        let queue = OperationQueue()
        var scans: [ScreenRecognition?] = []

        func copyImage(marker: NSPasteboard.PasteboardType? = nil) {
            board.clearContents()
            precondition(board.setData(image, forType: .png))
            if let marker { precondition(board.setData(Data(), forType: marker)) }
        }

        func drain() {
            queue.waitUntilAllOperationsAreFinished()
            // Recognition delivers its results asynchronously on the main queue.
            var done = false
            DispatchQueue.main.async { done = true }
            while !done { RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.01)) }
        }

        copyImage()
        var monitor: ScreenshotMonitor? = ScreenshotMonitor(board: board, queue: queue) { result in
            scans.append(try! result.get())
        }
        monitor?.poll(screenshotActive: true)
        drain()
        precondition(scans.isEmpty, "Ignore the existing clipboard when enabled")
        copyImage()
        monitor?.poll(screenshotActive: false)
        drain()
        precondition(scans.isEmpty, "Ignore an ordinary image")
        for marker in [NSPasteboard.restoredImage, NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType")] {
            copyImage(marker: marker)
            monitor?.poll(screenshotActive: true)
            drain()
            precondition(scans.isEmpty, "Skip restored and concealed images")
        }
        copyImage()
        monitor?.poll(screenshotActive: true)
        board.clearContents()
        board.setString("Newer copy", forType: .string)
        drain()
        precondition(scans.isEmpty, "Discard stale results")
        copyImage()
        monitor?.poll(screenshotActive: true)
        monitor?.poll(screenshotActive: true)
        drain()
        precondition(scans == [.text("Hello World")], "Scan each new screenshot once")
        copyImage()
        monitor?.poll(screenshotActive: true)
        monitor = nil
        drain()
        precondition(scans.count == 1, "Discard pending results when disabled")
    }

    @MainActor
    static func main() throws {
        let text = try ScreenRecognition.read(sample(text: "Hello World"))
        precondition(text == .text("Hello World"), "Expected plain text")
        let url = "https://example.com/scan?q=123"
        let mixed = try ScreenRecognition.read(sample(text: "Scan here", code: url))
        precondition(mixed == .qr([url]), "QR content should take priority over the caption")
        let empty = try ScreenRecognition.read(sample())
        precondition(empty == nil, "A blank selection should produce no copy")
        checkClipboard()
        print("Screen recognition checks passed.")
    }
}
