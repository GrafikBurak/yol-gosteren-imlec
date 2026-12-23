import AppKit
import ScreenCaptureKit

/// Alınan görüntü ve ekrandaki yeri. `cerceve` nokta cinsinden, sol üst köşeden (Core Graphics düzeni).
struct Kare {
    var jpeg: Data
    var boy: CGSize          // gönderilen görüntünün piksel boyu
    var cerceve: CGRect      // ekranın genel koordinattaki yeri

    /// Görüntü pikselinden ekran noktasına. Oranla çevirdiği için Retina ölçeği ayrıca hesaba girmez.
    func ekranda(_ k: CGRect) -> CGRect {
        let ox = cerceve.width / boy.width, oy = cerceve.height / boy.height
        return CGRect(x: cerceve.minX + k.minX * ox, y: cerceve.minY + k.minY * oy, width: k.width * ox, height: k.height * oy)
            .intersection(cerceve)
    }
}

enum Ekran {
    /// Uzun kenar. 2000'in üstünde Claude Code görüntüyü küçültüyor ve koordinat kayıyor, bu yüzden altında kalmalı.
    static let uzunKenar: CGFloat = ProcessInfo.processInfo.environment["OLCUM_KENAR"].flatMap(Double.init).map { CGFloat($0) } ?? 1568

    static func kimlik(_ s: NSScreen) -> CGDirectDisplayID {
        s.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID ?? CGMainDisplayID()
    }
    static func fareEkrani() -> NSScreen {
        NSScreen.screens.first { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) } ?? NSScreen.main ?? NSScreen.screens[0]
    }
    /// Core Graphics (sol üst) ile AppKit (sol alt) arasında çevirir, iki yöne de aynı işlem.
    static func cevir(_ r: CGRect) -> CGRect {
        CGRect(x: r.minX, y: (NSScreen.screens.first?.frame.maxY ?? 0) - r.maxY, width: r.width, height: r.height)
    }

    /// Kendi pencerelerimiz görüntüye girmez. `yalniz` verilirse o uygulamanın pencereleri çekilir (ölçüm için).
    static func cek(_ ekran: NSScreen, yalniz: String? = nil, kendimiz: Bool = false) async throws -> (CGImage, CGRect) {
        let icerik = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        let id = kimlik(ekran)
        guard let d = icerik.displays.first(where: { $0.displayID == id }) else {
            throw NSError(domain: "Ekran", code: 1, userInfo: [NSLocalizedDescriptionKey: "Ekran bulunamadı."])
        }
        let ben = icerik.windows.filter { $0.owningApplication?.processID == getpid() }
        let filtre: SCContentFilter
        if let yalniz {
            let p = icerik.windows.filter { $0.owningApplication?.bundleIdentifier == yalniz }
            filtre = SCContentFilter(display: d, including: p + (kendimiz ? ben : []))
        } else {
            filtre = SCContentFilter(display: d, excludingWindows: kendimiz ? [] : ben)
        }
        let a = SCStreamConfiguration()
        a.width = Int(CGFloat(d.width) * ekran.backingScaleFactor)
        a.height = Int(CGFloat(d.height) * ekran.backingScaleFactor)
        a.sourceRect = CGRect(x: 0, y: 0, width: d.width, height: d.height)   // tek pencere çekilirken de tam ekran düzeni
        a.showsCursor = false
        return (try await SCScreenshotManager.captureImage(contentFilter: filtre, configuration: a), CGDisplayBounds(id))
    }

    /// Ekranın küçük, gri bir özeti. Sayfa açıldı mı, durdu mu anlamak için.
    static func ozet(_ ekran: NSScreen, yalniz: String?) async -> [UInt8]? {
        guard let (g, _) = try? await cek(ekran, yalniz: yalniz) else { return nil }
        var b = [UInt8](repeating: 0, count: 160 * 90)
        b.withUnsafeMutableBytes { p in
            let c = CGContext(data: p.baseAddress, width: 160, height: 90, bitsPerComponent: 8, bytesPerRow: 160,
                              space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)
            c?.interpolationQuality = .medium; c?.draw(g, in: CGRect(x: 0, y: 0, width: 160, height: 90))
        }
        return b
    }
    /// Değişen noktaların oranı.
    static func fark(_ a: [UInt8], _ b: [UInt8]) -> Double {
        Double(zip(a, b).filter { abs(Int($0) - Int($1)) > 6 }.count) / Double(max(1, a.count))
    }

    static func kare(_ g: CGImage, cerceve: CGRect) -> Kare? {
        let o = min(1, uzunKenar / CGFloat(max(g.width, g.height)))
        let w = Int((CGFloat(g.width) * o).rounded()), h = Int((CGFloat(g.height) * o).rounded())
        guard let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        c.interpolationQuality = .high
        c.draw(g, in: CGRect(x: 0, y: 0, width: w, height: h))
        guard let k = c.makeImage(),
              let j = NSBitmapImageRep(cgImage: k).representation(using: .jpeg, properties: [.compressionFactor: 0.85]) else { return nil }
        return Kare(jpeg: j, boy: CGSize(width: w, height: h), cerceve: cerceve)
    }

    /// Gösterilen yerin tam çözünürlükte yakından hali. Üstüne işaret konmaz, konunca Claude yanlışı da onaylıyor. Dönen `cerceve` ekrandaki yeri.
    static func yakin(_ g: CGImage, cerceve: CGRect, hedef: CGRect) -> Kare? {
        let ol = CGFloat(g.width) / cerceve.width
        let kenar = max(170, max(hedef.width, hedef.height) * 5)
        let alan = CGRect(x: hedef.midX - kenar / 2, y: hedef.midY - kenar / 2, width: kenar, height: kenar).intersection(cerceve)
        let pk = CGRect(x: (alan.minX - cerceve.minX) * ol, y: (alan.minY - cerceve.minY) * ol, width: alan.width * ol, height: alan.height * ol).integral
        guard let parca = g.cropping(to: pk) else { return nil }
        let b = 900 / CGFloat(max(parca.width, parca.height)), w = Int(CGFloat(parca.width) * b), h = Int(CGFloat(parca.height) * b)
        guard let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        c.interpolationQuality = .high
        c.draw(parca, in: CGRect(x: 0, y: 0, width: w, height: h))
        guard let k = c.makeImage(), let j = NSBitmapImageRep(cgImage: k).representation(using: .jpeg, properties: [.compressionFactor: 0.85]) else { return nil }
        return Kare(jpeg: j, boy: CGSize(width: w, height: h), cerceve: alan)
    }

    /// Erişilebilirlik izni varsa Claude'un kutusunu altındaki gerçek düğmenin çerçevesine oturtur. İzin yoksa kutu aynen kalır.
    static func oturt(_ r: CGRect, pid: pid_t?) -> CGRect {
        guard AXIsProcessTrusted(), let pid else { return r }
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.3)
        var e: AXUIElement?
        guard AXUIElementCopyElementAtPosition(app, Float(r.midX), Float(r.midY), &e) == .success, let e, let f = cerceve(e),
              f.contains(CGPoint(x: r.midX, y: r.midY)) else { return r }
        let oran = (f.width * f.height) / max(1, r.width * r.height)
        return (0.3...4).contains(oran) ? f : r
    }
    static func cerceve(_ e: AXUIElement) -> CGRect? {
        var p: CFTypeRef?, b: CFTypeRef?
        guard AXUIElementCopyAttributeValue(e, kAXPositionAttribute as CFString, &p) == .success,
              AXUIElementCopyAttributeValue(e, kAXSizeAttribute as CFString, &b) == .success else { return nil }
        var n = CGPoint.zero, s = CGSize.zero
        AXValueGetValue(p as! AXValue, .cgPoint, &n); AXValueGetValue(b as! AXValue, .cgSize, &s)
        return s.width > 1 && s.height > 1 ? CGRect(origin: n, size: s) : nil
    }
}
