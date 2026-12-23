import AppKit
import Carbon.HIToolbox
import ServiceManagement

@MainActor final class Uygulama: NSObject, NSApplicationDelegate {
    private let rehber = Rehber(), kutu = SoruKutusu(), tanitim = Tanitim()
    private var simge: NSStatusItem!
    private var kisayol: EventHotKeyRef?, esc: EventHotKeyRef?
    private var kisayolCalisti = false
    static weak var ben: Uygulama?

    func applicationDidFinishLaunching(_ n: Notification) {
        Self.ben = self
        rehber.model = UserDefaults.standard.string(forKey: "model") ?? "opus"
        UserDefaults.standard.register(defaults: ["sesli": true, "sesliCevap": true]); rehber.dil.acik = UserDefaults.standard.bool(forKey: "sesliCevap"); kutu.sesli = UserDefaults.standard.bool(forKey: "sesli")
        rehber.durumDegisti = { [weak self] a in self?.escAyarla(a) }
        kutu.soruldu = { [weak self] s, ses in self?.rehber.sor(s, sesle: ses) }
        kutu.vazgecildi = { [weak self] in self?.rehber.birak() }
        var tip = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, e, _ in
            var id = EventHotKeyID()
            GetEventParameter(e, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
            let no = id.id
            DispatchQueue.main.async { MainActor.assumeIsolated { no == 1 ? Uygulama.ben?.soruAc() : Uygulama.ben?.vazgec() } }
            return noErr
        }, 1, &tip, nil, nil)
        kisayolCalisti = RegisterEventHotKey(UInt32(kVK_ANSI_G), UInt32(controlKey | optionKey), EventHotKeyID(signature: 0x59474931, id: 1),
                                             GetApplicationEventTarget(), 0, &kisayol) == noErr
        simge = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        simge.button?.image = Simge.cubuk()
        menuKur()
        tanitim.gerekirseAc()
    }

    private func menuKur() {
        let m = NSMenu()
        m.addItem(withTitle: kisayolCalisti ? "Sor  (Control + Option + G)" : "Sor  (kısayol alınamadı, başka uygulama kullanıyor)", action: #selector(soruAc), keyEquivalent: "").target = self
        m.addItem(.separator())
        for (ad, k) in [("Opus", "opus"), ("Sonnet", "sonnet")] {
            let i = m.addItem(withTitle: "Model: \(ad)", action: #selector(modelSec(_:)), keyEquivalent: "")
            i.target = self; i.representedObject = k; i.state = rehber.model == k ? .on : .off
        }
        m.addItem(.separator())
        let ses = m.addItem(withTitle: "Sesle sor (kutu açılınca dinle)", action: #selector(sesDegis), keyEquivalent: "")
        ses.target = self; ses.state = kutu.sesli ? .on : .off
        let cevap = m.addItem(withTitle: "Sesli cevap ver", action: #selector(cevapDegis), keyEquivalent: "")
        cevap.target = self; cevap.state = rehber.dil.acik ? .on : .off
        let giris = m.addItem(withTitle: "Mac açılınca başlat", action: #selector(girisDegis), keyEquivalent: "")
        giris.target = self; giris.state = SMAppService.mainApp.status == .enabled ? .on : .off
        let izin = m.addItem(withTitle: "Daireyi düğmeye tam oturt (erişilebilirlik izni)", action: #selector(axIste), keyEquivalent: "")
        izin.target = self; izin.state = AXIsProcessTrusted() ? .on : .off
        m.addItem(.separator())
        m.addItem(withTitle: "Kurulumu kontrol et", action: #selector(tanit), keyEquivalent: "").target = self
        m.addItem(withTitle: "Sürüm " + (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""), action: nil, keyEquivalent: "")
        m.addItem(withTitle: "Çık", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        simge.menu = m
    }
    @objc private func tanit() { tanitim.ac() }
    @objc private func modelSec(_ i: NSMenuItem) {
        rehber.model = i.representedObject as! String; UserDefaults.standard.set(rehber.model, forKey: "model"); menuKur()
    }
    @objc private func sesDegis() {
        kutu.sesli.toggle(); UserDefaults.standard.set(kutu.sesli, forKey: "sesli")
        if kutu.sesli { Kulak.izinIste() }
        menuKur()
    }
    @objc private func cevapDegis() {
        rehber.dil.acik.toggle(); rehber.dil.sus(); UserDefaults.standard.set(rehber.dil.acik, forKey: "sesliCevap"); menuKur()
    }
    @objc private func girisDegis() {
        let s = SMAppService.mainApp
        do { s.status == .enabled ? try s.unregister() : try s.register() } catch { NSSound.beep() }
        menuKur()
    }
    @objc private func axIste() {
        AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)
    }
    @objc func soruAc() {
        if kutu.acik { kutu.gonder(); return }      // ikinci basış: beklemeden gönder, konuşulmadıysa kapat
        let e = Ekran.fareEkrani()
        rehber.hazirla(ekran: e, pid: NSWorkspace.shared.frontmostApplication?.processIdentifier)
        kutu.ac(e)
    }
    func vazgec() { rehber.birak() }

    /// Esc yalnız imleç ekrandayken alınır, diğer zaman uygulamalara gider.
    private func escAyarla(_ a: Bool) {
        if a, esc == nil { RegisterEventHotKey(UInt32(kVK_Escape), 0, EventHotKeyID(signature: 0x59474931, id: 2), GetApplicationEventTarget(), 0, &esc) }
        if !a, let e = esc { UnregisterEventHotKey(e); esc = nil }
    }
}
