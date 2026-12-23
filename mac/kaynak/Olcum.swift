import AppKit
import AVFoundation
import Speech

/// Ölçüm araçları. Uygulamanın normal çalışmasında kullanılmaz.
/// --olc <görüntü.png> <soru> [model] [önceki soru] [önceki hedef] : tek görüntüde hedefi bulur, JSON yazar.
/// --sira <model> <soru> <görüntü> <görüntü> ...  : çok adımlı soruyu, sırayla verilen ekranlarda aynı oturumla ölçer.
/// --cek <uygulama kimliği> <çıktı.png>           : o uygulamanın penceresini tam ekran düzeninde kaydeder, ekrana bir şey çizmez.
/// --adimli <uygulama kimliği> <soru> <çıktı.png> [model] : çok adımlı akış. Yalnız ölçümde, gösterilen düğmeye erişilebilirlikle basar
///                                                 (kullanıcının tıklaması yerine), en fazla 6 adım, her adımı çıktı-1.png, çıktı-2.png diye kaydeder.
/// --dinle <ses dosyası>                         : mikrofonu açmadan, dosyadaki soruyu yazıya çevirir.
/// --canli <uygulama kimliği> <soru> <çıktı.png> [model] [saniye] : gerçek akış, yalnız o uygulamanın penceresi çekilir, imleçli görüntüyü kaydeder.
@MainActor enum Olcum {
    static var rehber: Rehber?, oturum: ClaudeOturumu?, kulak: Kulak?
    static func yaz(_ o: [String: Any]) {
        print(String(decoding: try! JSONSerialization.data(withJSONObject: o, options: [.sortedKeys, .withoutEscapingSlashes]), as: UTF8.self)); fflush(stdout)
    }
    static func d(_ r: CGRect) -> [Double] { r.isNull ? [] : [r.minX, r.minY, r.maxX, r.maxY].map { (Double($0) * 10).rounded() / 10 } }

    static func kaydet(_ g: CGImage, _ yol: String) {
        try? NSBitmapImageRep(cgImage: g).representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: yol))
    }
    /// Uygulamanın en öndeki penceresinin bulunduğu ekran. "-" verilirse öndeki uygulama ve fare ekranı.
    static func pencere(_ kimlik: String) -> (pid_t, NSScreen)? {
        if kimlik == "-" { return NSWorkspace.shared.frontmostApplication.map { ($0.processIdentifier, Ekran.fareEkrani()) } }
        guard let pid = NSRunningApplication.runningApplications(withBundleIdentifier: kimlik).first?.processIdentifier,
              let p = (CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? [])
                .first(where: { ($0[kCGWindowOwnerPID as String] as? pid_t) == pid && ($0[kCGWindowLayer as String] as? Int) == 0 }),
              let c = CGRect(dictionaryRepresentation: p[kCGWindowBounds as String] as! CFDictionary) else { return nil }
        let o = Ekran.cevir(c)
        return (pid, NSScreen.screens.first { $0.frame.contains(CGPoint(x: o.midX, y: o.midY)) } ?? NSScreen.screens[0])
    }

    static func baslat(_ a: [String]) {
        if a[0] == "--olc", a.count >= 3 {
            guard let s = CGImageSourceCreateWithURL(URL(fileURLWithPath: a[1]) as CFURL, nil), let g = CGImageSourceCreateImageAtIndex(s, 0, nil) else { print("görüntü yok"); exit(1) }
            let k = Ekran.kare(g, cerceve: CGRect(x: 0, y: 0, width: g.width, height: g.height))!
            let bas = Date()
            do { oturum = try ClaudeOturumu(model: a.count > 3 ? a[3] : "opus") } catch { print(error.localizedDescription); exit(1) }
            oturum!.sor(jpeg: k.jpeg, boy: k.boy, metin: "Soru: \(a[2])" + (a.count > 5 ? Rehber.duzeltmeNotu(a[4], a[5]) : "")) { r in
                switch r {
                case .success(let x): yaz(["soru": a[2], "hedef": x.hedef, "bulundu": x.bulundu, "soz": x.soz, "son": x.son, "kutu": d(k.ekranda(x.kutu)), "sn": (Date().timeIntervalSince(bas) * 10).rounded() / 10])
                case .failure(let h): yaz(["soru": a[2], "hata": h.localizedDescription])
                }
                oturum?.kapat(); exit(0)
            }
        } else if a[0] == "--yakin", a.count >= 7 {   // --yakin <görüntü> <hedef adı> <sol> <üst> <sağ> <alt> : yakından kontrolü ölçer
            guard let s = CGImageSourceCreateWithURL(URL(fileURLWithPath: a[1]) as CFURL, nil), let g = CGImageSourceCreateImageAtIndex(s, 0, nil) else { print("görüntü yok"); exit(1) }
            let v = a[3...6].map { CGFloat(Double($0)! / 2) }   // Retina pikselinden noktaya
            let k = Ekran.yakin(g, cerceve: CGRect(x: 0, y: 0, width: g.width / 2, height: g.height / 2), hedef: CGRect(x: v[0], y: v[1], width: v[2] - v[0], height: v[3] - v[1]))!, bas = Date()
            if a.count > 7 { try? k.jpeg.write(to: URL(fileURLWithPath: a[7])) }
            do { oturum = try ClaudeOturumu(model: "opus") } catch { print(error.localizedDescription); exit(1) }
            oturum!.sor(jpeg: k.jpeg, boy: k.boy, metin: Rehber.yakinSorusu(a[2])) { r in
                if case .success(let x) = r { let e = k.ekranda(x.kutu); yaz(["hedef": x.hedef, "bulundu": x.bulundu, "kutu": [e.minX, e.minY, e.maxX, e.maxY].map { (Double($0) * 2).rounded() }, "sn": (Date().timeIntervalSince(bas) * 10).rounded() / 10]) } else { print("hata") }
                oturum?.kapat(); exit(0)
            }
        } else if a[0] == "--sira", a.count >= 4 {
            do { oturum = try ClaudeOturumu(model: a[1]) } catch { print(error.localizedDescription); exit(1) }
            func adim(_ i: Int) {
                guard i < a.count else { oturum?.kapat(); exit(0) }
                guard let s = CGImageSourceCreateWithURL(URL(fileURLWithPath: a[i]) as CFURL, nil), let g = CGImageSourceCreateImageAtIndex(s, 0, nil) else { print("görüntü yok"); exit(1) }
                let k = Ekran.kare(g, cerceve: CGRect(x: 0, y: 0, width: g.width, height: g.height))!, bas = Date()
                oturum!.sor(jpeg: k.jpeg, boy: k.boy, metin: i == 3 ? "Soru: \(a[2])" : "Kullanıcı gösterdiğin yere tıkladı. Yeni ekran bu. Aynı soru için sıradaki adım ne?") { r in
                    if case .success(let x) = r { yaz(["adim": i - 2, "hedef": x.hedef, "bulundu": x.bulundu, "soz": x.soz, "son": x.son, "kaydir": x.kaydir, "kutu": d(k.ekranda(x.kutu)), "sn": (Date().timeIntervalSince(bas) * 10).rounded() / 10]) }
                    if case .failure(let h) = r { print(h.localizedDescription); exit(1) }
                    adim(i + 1)
                }
            }
            adim(3)
        } else if a[0] == "--dinle", a.count == 2 {
            let k = Kulak(); kulak = k; let bas = Date()
            SFSpeechRecognizer.requestAuthorization { s in DispatchQueue.main.async {
                guard s == .authorized else { print("ses tanıma izni yok", s.rawValue); exit(1) }
                k.dosya(a[1]) { m in
                    print("apple  :", m, "|", String(format: "%.1f sn", Date().timeIntervalSince(bas))); let b2 = Date()
                    k.dosyaWhisper(a[1]) { w in print("whisper:", w, "|", String(format: "%.1f sn", Date().timeIntervalSince(b2))); exit(0) }
                }
                print("mikrofon izni:", AVCaptureDevice.authorizationStatus(for: .audio) == .authorized ? "var" : "yok"); fflush(stdout)
            } }
        } else if a[0] == "--tanit", a.count == 2 {     // kurulum penceresinin üç halini resme çizer, ekranda açmaz
            let t = Tanitim()
            t.resim(.init(claude: .yok, ekran: false, mikrofon: .notDetermined), a[1] + "-1.png")
            t.resim(.init(claude: .girissiz, ekran: false, mikrofon: .denied, istendi: true), a[1] + "-2.png")
            t.resim(.init(claude: .hazir, ekran: true, mikrofon: .authorized), a[1] + "-3.png")
            let c = Simge.cubuk(), r = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 180, pixelsHigh: 180, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
            NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: r); c.draw(in: CGRect(x: 0, y: 0, width: 180, height: 180)); try? r.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: a[1] + "-cubuk.png"))
            ClaudeOturumu.durumuBul { d in print("claude:", d, ClaudeOturumu.cliYolu() ?? "yok"); exit(0) }
        } else if a[0] == "--cek", a.count == 3 {
            guard let (_, e) = pencere(a[1]) else { print("pencere yok"); exit(1) }
            Task { @MainActor in
                do { let (g, c) = try await Ekran.cek(e, yalniz: a[1]); kaydet(g, a[2]); print(d(c), g.width, g.height, e.localizedName); exit(0) }
                catch { print(error.localizedDescription); exit(1) }
            }
        } else if (a[0] == "--canli" || a[0] == "--adimli"), a.count >= 4 {
            let adimli = a[0] == "--adimli"; var no = 0
            guard let (pid, ekran) = pencere(a[1]) else { print("pencere yok"); exit(1) }
            let r = Rehber(); rehber = r
            r.model = a.count > 4 ? a[4] : "opus"; r.dil.acik = false; r.yalniz = a[1] == "-" ? nil : a[1]
            r.adimGeldi = { x, h, sn in
                yaz(["soru": a[2], "hedef": x.hedef, "bulundu": x.bulundu, "soz": x.soz, "son": x.son, "ekranda": d(h), "sn": (sn * 10).rounded() / 10, "ekran": ekran.localizedName])
                Task { @MainActor in
                    try? await Task.sleep(nanoseconds: ProcessInfo.processInfo.environment["OLCUM_KAYMA"] == nil ? 2_200_000_000 : 8_000_000_000)
                    no += 1
                    if a[3] != "-", let (g, _) = try? await Ekran.cek(ekran, yalniz: r.yalniz, kendimiz: true) {
                        kaydet(g, adimli ? a[3].replacingOccurrences(of: ".png", with: "-\(no).png") : a[3])
                    }
                    // Kaydırma adımında tekerlek olayı benzetilir, yeniden bakıyor mu diye.
                    if adimli, x.bulundu, x.kaydir, no < 3 { print("kaydırıldı"); fflush(stdout); r.kaydirildi(); return }
                    if adimli, x.bulundu, !x.son, no < 6 {
                        let n = CGPoint(x: h.midX, y: h.midY); var e: AXUIElement?
                        let s = AXUIElementCopyElementAtPosition(AXUIElementCreateApplication(pid), Float(n.x), Float(n.y), &e)
                        // Bazı satırlar basmayı kabul etmiyor. OLCUM_KOMUT verilirse n. adımda onun n. satırı çalışır (ör. sayfayı geç açan komut).
                        let komut = (ProcessInfo.processInfo.environment["OLCUM_KOMUT"] ?? "").split(separator: "\n").map(String.init)
                        var oldu = false
                        if no <= komut.count { let p = Process(); p.launchPath = "/bin/sh"; p.arguments = ["-c", komut[no - 1]]; try? p.run(); oldu = true }
                        else { oldu = s == .success && e.map { AXUIElementPerformAction($0, kAXPressAction as CFString) } == .success }
                        print("basıldı:", oldu); fflush(stdout)
                        r.tiklandi(n); return
                    }
                    if x.bulundu {
                        r.tiklandi(CGPoint(x: h.maxX + 200, y: h.maxY + 200))
                        print("boş yere tıklayınca:", r.durum == .bos && !r.perde.acik ? "kapandı" : "KAPANMADI"); fflush(stdout)
                    }
                    r.birak(); exit(0)
                }
            }
            let env = ProcessInfo.processInfo.environment
            r.olcumKaymasi = CGFloat(Double(env["OLCUM_KAYMA"] ?? "") ?? 0)
            r.duzeltildi = { yaz(["düzeltildi": d($0)]) }
            r.hazirla(ekran: ekran, pid: pid); r.sor(a[2])
        } else { print("kullanım: Olcum.swift başındaki açıklama"); exit(1) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 60) { print("süre doldu"); exit(2) }
    }
}
