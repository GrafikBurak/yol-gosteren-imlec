import AppKit
import AVFoundation

/// Kurulum penceresi. Claude Code ya da ekran izni eksikken kendiliğinden açılır, hazır olunca bir daha çıkmaz.
@MainActor final class Tanitim: NSObject, NSWindowDelegate {
    struct Satir { var tamam: Bool; var ad: String; var not: String; var dugme: String?; var is_: () -> Void = {} }
    struct Hal { var claude: ClaudeOturumu.Durum?; var ekran: Bool; var mikrofon: AVAuthorizationStatus; var istendi = false }

    private var pencere: NSWindow?, saat: Timer?
    private var claude: ClaudeOturumu.Durum?, sonBakis = Date.distantPast, bakiyor = false
    private var istendi = false, sonHal = ""

    /// Eksik varsa pencereyi açar.
    func gerekirseAc() {
        if !CGPreflightScreenCaptureAccess() { ac(); return }
        ClaudeOturumu.durumuBul { [weak self] d in self?.claude = d; if d != .hazir { self?.ac() } }
    }
    func ac() {
        if pencere == nil {
            let p = NSWindow(contentRect: .zero, styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
            p.titlebarAppearsTransparent = true; p.titleVisibility = .hidden; p.title = "Yol Gösteren İmleç"
            p.isReleasedWhenClosed = false; p.delegate = self; p.appearance = NSAppearance(named: .darkAqua); p.isMovableByWindowBackground = true
            pencere = p
        }
        sonHal = ""; yenile(); pencere?.center()
        NSApp.activate(ignoringOtherApps: true); pencere?.makeKeyAndOrderFront(nil)
        saat?.invalidate()
        saat = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.yenile() } }
    }
    func windowWillClose(_ n: Notification) { saat?.invalidate(); saat = nil }

    private func yenile() {
        if claude != .hazir, !bakiyor, Date().timeIntervalSince(sonBakis) > 3 {
            bakiyor = true; sonBakis = Date()
            ClaudeOturumu.durumuBul { [weak self] d in self?.claude = d; self?.bakiyor = false; self?.yenile() }
        }
        let h = Hal(claude: claude, ekran: CGPreflightScreenCaptureAccess(), mikrofon: AVCaptureDevice.authorizationStatus(for: .audio), istendi: istendi)
        guard "\(h)" != sonHal, let pencere else { return }
        sonHal = "\(h)"
        let v = gorunum(h), ust = pencere.frame.maxY
        pencere.setContentSize(v.frame.size); pencere.contentView = v
        if pencere.isVisible { pencere.setFrameTopLeftPoint(CGPoint(x: pencere.frame.minX, y: ust)) }
    }

    static func adres(_ s: String) { if let u = URL(string: s) { NSWorkspace.shared.open(u) } }
    private func yenidenBaslat() {
        let p = Process(); p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = ["-c", "sleep 0.8; open \"$0\"", Bundle.main.bundlePath]
        try? p.run(); NSApp.terminate(nil)
    }

    private func satirlar(_ h: Hal) -> [Satir] {
        var c = Satir(tamam: false, ad: "Claude Code", not: "Bakıyorum", dugme: nil)
        switch h.claude {
        case .hazir?: c = Satir(tamam: true, ad: "Claude Code", not: "Kurulu ve girişi yapılmış", dugme: nil)
        case .girissiz?: c = Satir(tamam: false, ad: "Claude Code", not: "Terminal'de claude yaz ve giriş yap.", dugme: "Terminal'i aç") {
            NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Utilities/Terminal.app")) }
        case .yok?: c = Satir(tamam: false, ad: "Claude Code", not: "Kurulu değil. Önce bunu kurup giriş yap.", dugme: "Kurulum sayfası") { Self.adres("https://claude.com/claude-code") }
        case nil: break
        }
        let e = h.ekran ? Satir(tamam: true, ad: "Ekran kaydı izni", not: "Verildi", dugme: nil)
            : h.istendi ? Satir(tamam: false, ad: "Ekran kaydı izni", not: "Listeden aç, sonra yeniden başlat.", dugme: "Yeniden başlat") { [weak self] in self?.yenidenBaslat() }
            : Satir(tamam: false, ad: "Ekran kaydı izni", not: "Sorduğun an ekranına bakabilsin diye", dugme: "İzin ver") { [weak self] in
                self?.istendi = true
                if !CGRequestScreenCaptureAccess() { Self.adres("x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") }
                self?.yenile() }
        let m = h.mikrofon == .authorized ? Satir(tamam: true, ad: "Mikrofon izni", not: "Verildi", dugme: nil)
            : Satir(tamam: false, ad: "Mikrofon izni", not: "Sesle sormak istersen. Yazarak da sorabilirsin.", dugme: h.mikrofon == .notDetermined ? "İzin ver" : "Ayarları aç") {
                if h.mikrofon == .notDetermined { Kulak.izinIste() } else { Self.adres("x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone") } }
        return [c, e, m]
    }

    func gorunum(_ h: Hal) -> NSView {
        let en: CGFloat = 520, kenar: CGFloat = 32
        func yazi(_ s: String, _ boy: CGFloat, _ k: NSFont.Weight, _ r: NSColor = .labelColor) -> NSTextField {
            let t = NSTextField(wrappingLabelWithString: s); t.font = .systemFont(ofSize: boy, weight: k); t.textColor = r; t.isSelectable = false; return t
        }
        let v = NSView(frame: CGRect(x: 0, y: 0, width: en, height: 462)); v.wantsLayer = true
        v.layer?.backgroundColor = NSColor(srgbRed: 0.07, green: 0.09, blue: 0.13, alpha: 1).cgColor
        var y = v.frame.height - 116
        let s = NSImageView(frame: CGRect(x: kenar - 8, y: y, width: 84, height: 84))
        s.image = Bundle.main.image(forResource: "Simge") ?? NSApp.applicationIconImage; s.imageScaling = .scaleProportionallyUpOrDown; v.addSubview(s)
        let b = yazi("Yol Gösteren İmleç", 24, .bold); b.frame = CGRect(x: 118, y: y + 40, width: 370, height: 30); v.addSubview(b)
        let a = yazi("Bir programda takılınca sor, basacağın yeri göstersin.", 13, .regular, .secondaryLabelColor); a.frame = CGRect(x: 118, y: y + 18, width: 380, height: 18); v.addSubview(a)
        y -= 14
        for r in satirlar(h) {
            y -= 58
            let k = NSView(frame: CGRect(x: kenar, y: y, width: en - kenar * 2, height: 52)); k.wantsLayer = true
            k.layer?.backgroundColor = NSColor(white: 1, alpha: 0.05).cgColor; k.layer?.cornerRadius = 12
            let i = NSImageView(frame: CGRect(x: 14, y: 14, width: 24, height: 24))
            i.image = NSImage(systemSymbolName: r.tamam ? "checkmark.circle.fill" : "circle", accessibilityDescription: r.tamam ? "Tamam" : "Eksik")
            i.symbolConfiguration = .init(pointSize: 18, weight: .medium); i.contentTintColor = r.tamam ? .systemGreen : .tertiaryLabelColor; k.addSubview(i)
            let yer: CGFloat = r.dugme == nil ? 390 : 262
            let ad = yazi(r.ad, 14, .semibold); ad.frame = CGRect(x: 48, y: 27, width: yer, height: 18); k.addSubview(ad)
            let n = yazi(r.not, 11.5, .regular, .secondaryLabelColor); n.frame = CGRect(x: 48, y: 9, width: yer + 12, height: 16); n.maximumNumberOfLines = 1; n.lineBreakMode = .byTruncatingTail; k.addSubview(n)
            if let d = r.dugme { let g = Dugme(d, r.is_); g.frame = CGRect(x: k.frame.width - 136, y: 11, width: 126, height: 30); k.addSubview(g) }
            v.addSubview(k)
        }
        y -= 84
        var x = kenar
        for t in ["Control", "Option", "G"] {
            let g = t == "G" ? CGFloat(44) : 84
            let k = NSView(frame: CGRect(x: x, y: y + 14, width: g, height: 40)); k.wantsLayer = true; k.layer?.cornerRadius = 9
            k.layer?.backgroundColor = NSColor(white: 1, alpha: 0.1).cgColor; k.layer?.borderWidth = 1; k.layer?.borderColor = NSColor(white: 1, alpha: 0.16).cgColor
            let l = yazi(t, 14, .semibold); l.alignment = .center; l.frame = CGRect(x: 0, y: 11, width: g, height: 18); k.addSubview(l); v.addSubview(k); x += g + 8
        }
        let u = yazi("Üçüne birden bas ve sor.\nKapatmak için Esc.", 13, .medium); u.frame = CGRect(x: x + 10, y: y + 15, width: en - x - kenar, height: 38); v.addSubview(u)
        let g = yazi("Sorduğun an ekran görüntün Claude'a gider, Mac'ine kaydedilmez.\nŞifren ekrandayken sorma. Yanılabilir, geri dönüşü olmayan şeylerde kendin de bak.", 11, .regular, .tertiaryLabelColor)
        g.frame = CGRect(x: kenar, y: 24, width: en - kenar * 2, height: 32); v.addSubview(g)
        return v
    }
    /// Yalnız deneme: pencereyi ekranda açmadan resme çizer.
    func resim(_ h: Hal, _ yol: String) {
        let v = gorunum(h); v.appearance = NSAppearance(named: .darkAqua)
        guard let r = v.bitmapImageRepForCachingDisplay(in: v.bounds) else { return }
        v.cacheDisplay(in: v.bounds, to: r); try? r.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: yol))
    }
}

private final class Dugme: NSButton {
    private var is_: () -> Void = {}
    convenience init(_ ad: String, _ i: @escaping () -> Void) {
        self.init(title: ad, target: nil, action: nil); is_ = i; bezelStyle = .rounded; controlSize = .regular
        target = self; action = #selector(bas)
    }
    @objc private func bas() { is_() }
}

/// Menü çubuğu simgesi: logodaki iki imleç, tek renk.
enum Simge {
    static func cubuk() -> NSImage {
        let n: [(CGFloat, CGFloat)] = [(0, 0), (0, 25), (6.2, 19.6), (10.2, 28.6), (14.6, 26.7), (10.7, 17.9), (18.6, 17.6)]
        let r = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { _ in
            for (x, y, s) in [(CGFloat(1.4), CGFloat(1.4), CGFloat(0.43)), (11.3, 9.8, 0.25)] {
                let p = NSBezierPath(); for (i, k) in n.enumerated() { let q = NSPoint(x: x + k.0 * s, y: y + k.1 * s); i == 0 ? p.move(to: q) : p.line(to: q) }
                p.close(); p.lineJoinStyle = .round; p.lineWidth = 0.8; NSColor.black.set(); p.fill(); p.stroke()
            }
            return true
        }
        r.isTemplate = true; r.accessibilityDescription = "Yol Gösteren İmleç"; return r
    }
}
