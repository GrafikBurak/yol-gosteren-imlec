import AppKit

private final class AnahtarPanel: NSPanel { override var canBecomeKey: Bool { true } }

/// Kısayolla açılan tek satırlık soru kutusu. Öndeki uygulamayı arkaya atmaz.
final class SoruKutusu: NSObject, NSTextFieldDelegate, NSWindowDelegate {
    private let panel: AnahtarPanel
    private let alan = NSTextField()
    var soruldu: ((String, Bool) -> Void)?      // soru, sesle mi soruldu
    var vazgecildi: (() -> Void)?
    var sesli = true
    private let kulak = Kulak()
    private let mikrofon = NSImageView()
    private var kapaniyor = false, sesle = false

    override init() {
        panel = AnahtarPanel(contentRect: CGRect(x: 0, y: 0, width: 560, height: 64), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        super.init()
        panel.level = .screenSaver; panel.isOpaque = false; panel.backgroundColor = .clear; panel.hasShadow = true
        panel.hidesOnDeactivate = false; panel.isReleasedWhenClosed = false; panel.delegate = self
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        let v = NSView(frame: panel.frame); v.wantsLayer = true
        v.layer?.backgroundColor = NSColor(white: 0.07, alpha: 0.97).cgColor; v.layer?.cornerRadius = 18
        v.layer?.borderWidth = 1.5; v.layer?.borderColor = NSColor(srgbRed: 0.2, green: 0.62, blue: 1, alpha: 0.8).cgColor
        alan.frame = CGRect(x: 56, y: 16, width: 482, height: 30)
        alan.font = .systemFont(ofSize: 21, weight: .medium); alan.textColor = .white
        alan.isBordered = false; alan.drawsBackground = false; alan.focusRingType = .none
        alan.cell?.usesSingleLineMode = true; alan.cell?.isScrollable = true
        alan.delegate = self
        v.addSubview(alan)
        mikrofon.frame = CGRect(x: 18, y: 18, width: 28, height: 28); mikrofon.wantsLayer = true
        mikrofon.symbolConfiguration = .init(pointSize: 19, weight: .semibold)
        v.addSubview(mikrofon); panel.contentView = v
        kulak.duyuldu = { [weak self] m in
            if let m { self?.alan.stringValue = m } else { self?.goster(dinliyor: true, "Duyuyorum") }
        }
        kulak.ceviriyor = { [weak self] in self?.goster(dinliyor: true, "Yazıya çeviriyorum") }
        kulak.bitti = { [weak self] m in
            guard let self else { return }
            self.alan.stringValue = m; self.sesle = true
            // Ne anladığını görecek kadar bekle, düzeltmeye başlarsa kendiliğinden gönderme.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in if let self, self.sesle, self.acik { self.gonder() } }
        }
        kulak.olmadi = { [weak self] m in self?.goster(dinliyor: false, m) }
    }
    var acik: Bool { panel.isVisible }
    private func goster(dinliyor: Bool, _ ipucu: String) {
        mikrofon.image = NSImage(systemSymbolName: dinliyor ? "mic.fill" : "keyboard", accessibilityDescription: nil)
        mikrofon.contentTintColor = dinliyor ? NSColor(srgbRed: 0.2, green: 0.62, blue: 1, alpha: 1) : NSColor(white: 1, alpha: 0.45)
        alan.placeholderAttributedString = NSAttributedString(string: ipucu,
            attributes: [.foregroundColor: NSColor(white: 1, alpha: 0.4), .font: NSFont.systemFont(ofSize: 21)])
        mikrofon.layer?.removeAnimation(forKey: "nefes")
        guard dinliyor else { return }
        let a = CABasicAnimation(keyPath: "opacity"); a.fromValue = 1; a.toValue = 0.35; a.duration = 0.6
        a.autoreverses = true; a.repeatCount = .infinity; mikrofon.layer?.add(a, forKey: "nefes")
    }
    func ac(_ ekran: NSScreen) {
        alan.stringValue = ""; kapaniyor = false; sesle = false
        let f = ekran.visibleFrame
        panel.setFrameOrigin(CGPoint(x: f.midX - 280, y: f.minY + f.height * 0.62))
        panel.makeKeyAndOrderFront(nil); panel.makeFirstResponder(alan)
        goster(dinliyor: sesli, sesli ? "Dinliyorum, sor ya da yaz" : "Neyi arıyorsun?")
        if sesli { kulak.basla() }
    }
    func kapat() { kapaniyor = true; kulak.dur(); panel.orderOut(nil) }
    /// Kutudaki soruyu gönderir, boşsa vazgeçer.
    func gonder() {
        if kulak.simdiBitir() { return }
        let m = alan.stringValue.trimmingCharacters(in: .whitespacesAndNewlines), s = sesle
        kapat(); m.isEmpty ? vazgecildi?() : soruldu?(m, s)
    }
    /// Elle yazmaya başlayınca mikrofon kapanır.
    func controlTextDidChange(_ n: Notification) { sesle = false; kulak.dur(); goster(dinliyor: false, "") }
    /// Başka yere tıklayınca kutu kapanır.
    func windowDidResignKey(_ n: Notification) { if !kapaniyor { kapat(); vazgecildi?() } }
    func control(_ c: NSControl, textView: NSTextView, doCommandBy s: Selector) -> Bool {
        if s == #selector(NSResponder.insertNewline(_:)) {
            gonder()
            return true
        }
        if s == #selector(NSResponder.cancelOperation(_:)) { kapat(); vazgecildi?(); return true }
        return false
    }
}
