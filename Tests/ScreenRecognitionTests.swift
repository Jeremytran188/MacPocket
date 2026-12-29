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
        var suggestions: [ScreenshotSuggestion] = []
        var visible: ScreenshotSuggestion?

        func copyImage(_ data: Data? = nil, marker: NSPasteboard.PasteboardType? = nil) {
            board.clearContents()
            precondition(board.setData(data ?? image, forType: .png))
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
        var monitor: ScreenshotMonitor? = ScreenshotMonitor(board: board, queue: queue, onClipboardChange: {
            visible = nil
        }) { suggestion in
            visible = suggestion
            suggestions.append(suggestion)
        }
        monitor?.poll(screenshotActive: true)
        drain()
        precondition(suggestions.isEmpty, "Ignore the existing clipboard when enabled")
        copyImage()
        monitor?.poll(screenshotActive: false)
        drain()
        precondition(suggestions.isEmpty, "Ignore an ordinary image")
        for marker in [NSPasteboard.restoredImage, NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType")] {
            copyImage(marker: marker)
            monitor?.poll(screenshotActive: true)
            drain()
            precondition(suggestions.isEmpty, "Skip restored and concealed images")
        }
        let blank = sample()
        copyImage(blank)
        monitor?.poll(screenshotActive: true)
        drain()
        precondition(suggestions.isEmpty && board.data(forType: .png) == blank, "Ignore blank screenshots")
        copyImage()
        monitor?.poll(screenshotActive: true)
        board.clearContents()
        board.setString("Newer copy", forType: .string)
        drain()
        precondition(suggestions.isEmpty, "Discard stale results")
        copyImage()
        let change = board.changeCount
        monitor?.poll(screenshotActive: true)
        monitor?.poll(screenshotActive: true)
        drain()
        precondition(suggestions.count == 1 && visible?.scan == .text("Hello World"), "Suggest once")
        precondition(board.changeCount == change && board.data(forType: .png) == image, "Keep the screenshot")
        precondition(visible?.actionTitle == "Copy Text")
        precondition(visible?.copyIfCurrent() == true && board.string(forType: .string) == "Hello World")

        let url = "https://example.com/scan?q=123"
        let qr = sample(text: "Scan here", code: url)
        copyImage(qr)
        monitor?.poll(screenshotActive: true)
        drain()
        precondition(visible?.actionTitle == "Copy QR Content" && board.data(forType: .png) == qr)
        precondition(visible?.copyIfCurrent() == true && board.string(forType: .string) == url)

        copyImage()
        monitor?.poll(screenshotActive: true)
        drain()
        board.clearContents()
        board.setString("Newer copy", forType: .string)
        precondition(visible?.copyIfCurrent() == false, "Reject a stale click before the next poll")
        precondition(board.string(forType: .string) == "Newer copy")
        monitor?.poll(screenshotActive: false)
        precondition(visible == nil, "Dismiss the suggestion when the clipboard changes")

        let count = suggestions.count
        copyImage()
        monitor?.poll(screenshotActive: true)
        monitor = nil
        drain()
        precondition(suggestions.count == count, "Discard pending results when disabled")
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
