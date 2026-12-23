import AppKit

/// Akış: soru, görüntü, Claude, imleç, kullanıcının tıklaması, sıradaki adım. Uygulama hiçbir yere kendisi tıklamaz.
@MainActor final class Rehber {
    enum Durum { case bos, bakiyor, bekliyor }
    let perde = Perde(), dil = Dil()
    var model = "opus"
    var yalniz: String?                       // yalnız ölçüm için: görüntü tek uygulamadan alınır
    var adimGeldi: ((Adim, CGRect, Double) -> Void)?
    var olcumKaymasi: CGFloat = 0             // yalnız ölçüm: imleci bilerek yanlış yere koyar
    var duzeltildi: ((CGRect) -> Void)?
    var durumDegisti: ((Bool) -> Void)?
    private(set) var durum = Durum.bos
    private(set) var hedef = CGRect.null      // CG koordinatı
    private var claude: ClaudeOturumu?
    private var kontrol: ClaudeOturumu?       // yakından bakan ayrı oturum, ilk cevabı bilmez
    private var ekran = NSScreen.screens[0]
    private var pid: pid_t?
    private var sonMetin = "", bakis = 0
    private var soru = "", adimNo = 0, tur = 0, sonAdim = false, bayat = false, kaydirma = false
    private var sonKaydirma = Date.distantPast, ilkOzet: [UInt8]?
    private var izleyici: Any?, tekerlek: Any?
    private var onceki: (soru: String, hedef: String, an: Date)?

    /// Kısayola basılınca: Claude'u soru yazılırken ısıtır.
    func hazirla(ekran: NSScreen, pid: pid_t?) {
        birak()
        self.ekran = ekran; self.pid = pid
        claude = try? ClaudeOturumu(model: model); kontrol = try? ClaudeOturumu(model: model)
    }

    /// Sesle sorulunca İngilizce menü adları yanlış yazılabiliyor, Claude ekrandaki ada bakarak düzeltsin.
    static let sesNotu = " (Soru sesle söylendi, İngilizce adlar yanlış yazılmış olabilir. Ekrandaki sesçe en yakın ada göre anla.)"

    func sor(_ s: String, sesle: Bool = false) {
        soru = s; adimNo = 0
        do { if claude == nil { claude = try ClaudeOturumu(model: model) } } catch { durumDegisti?(true); perde.ac(NSEvent.mouseLocation, ""); return sonNot(error.localizedDescription) }
        durumDegisti?(true)
        izleyici = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDown) { [weak self] _ in
            let n = Ekran.cevir(CGRect(origin: NSEvent.mouseLocation, size: .zero)).origin
            MainActor.assumeIsolated { self?.tiklandi(n) }
        }
        tekerlek = NSEvent.addGlobalMonitorForEvents(matching: .scrollWheel) { [weak self] _ in
            MainActor.assumeIsolated { self?.kaydirildi() }
        }
        perde.ac(NSEvent.mouseLocation, "Ekranına bakıyorum")
        bak("Soru: \(s)" + (sesle ? Self.sesNotu : "") + oncekiNot())
    }

    /// "Orası değil" diyebilsin diye son 90 saniyenin sorusu yeni soruya eklenir.
    private func oncekiNot() -> String {
        guard let o = onceki, Date().timeIntervalSince(o.an) < 90 else { return "" }
        return Self.duzeltmeNotu(o.soru, o.hedef)
    }
    static func duzeltmeNotu(_ soru: String, _ hedef: String) -> String {
        " (Az önce \"\(soru)\" diye sormuştu, sen \"\(hedef)\" öğesini gösterdin. Yeni söz bunun düzeltmesi olabilir: \"orası değil\" gibi bir şey diyorsa aynı öğeyi bir daha gösterme. Alakasızsa öncekini unut.)"
    }

    private func bak(_ metin: String) {
        durum = .bakiyor; bayat = false; tur += 1; bakis += 1; sonMetin = metin
        let t = tur, bas = Date(), b = bakis
        DispatchQueue.main.asyncAfter(deadline: .now() + 45) { [weak self] in
            guard let self, b == self.bakis, self.durum == .bakiyor else { return }
            self.sonNot("Claude'dan cevap gelmedi. İnternetine bak, yeniden sor.")
        }
        Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                let (g, c) = try await Ekran.cek(ekran, yalniz: yalniz)
                guard t == tur, let k = Ekran.kare(g, cerceve: c) else { return }
                claude?.sor(jpeg: k.jpeg, boy: k.boy, metin: metin) { [weak self] s in
                    MainActor.assumeIsolated { guard let self, t == self.tur else { return }; self.cevap(s, k, g, Date().timeIntervalSince(bas)) }
                }
            } catch {
                guard t == tur else { return }
                sonNot(CGPreflightScreenCaptureAccess() ? error.localizedDescription : "Ekran kaydı izni yok. Sistem Ayarları, Gizlilik ve Güvenlik, Ekran Kaydı.")
            }
        }
    }

    private func cevap(_ s: Result<Adim, Error>, _ k: Kare, _ g: CGImage, _ sure: Double) {
        bakis += 1
        switch s {
        case .failure(ClaudeHatasi.modelYok) where model != "sonnet":       // hesabında Opus yoksa Sonnet'le devam eder
            model = "sonnet"; claude?.kapat(); claude = try? ClaudeOturumu(model: model); kontrol?.kapat(); kontrol = nil; bak(sonMetin)
        case .failure(let h): sonNot(h.localizedDescription)
        case .success(let a):
            // Claude bakarken kullanıcı bir yere daha tıkladıysa ekran değişmiştir, yeniden bak.
            if bayat { return bak("Bu arada ekran değişti. Yeni ekran bu. Aynı soru için sıradaki adım ne?") }
            guard a.bulundu else { adimGeldi?(a, .null, sure); dil.soyle(a.soz); return sonNot(a.soz.isEmpty ? "Bunu ekranda bulamadım." : a.soz) }
            adimNo += 1; sonAdim = a.son && !a.kaydir; kaydirma = a.kaydir; onceki = (soru, a.hedef, Date())
            hedef = a.kaydir ? k.ekranda(a.kutu) : Ekran.oturt(k.ekranda(a.kutu), pid: pid)
            hedef.origin.y += olcumKaymasi
            durum = .bekliyor
            perde.git(Ekran.cevir(hedef), a.soz) { [weak self] in self?.dil.soyle(a.soz) }
            adimGeldi?(a, hedef, sure)
            let t = tur
            if !a.kaydir { yakindanBak(a, k, g) }
            ilkOzet = nil
            Task { @MainActor [weak self] in
                guard let self else { return }
                let o = await Ekran.ozet(ekran, yalniz: yalniz); if t == tur, durum == .bekliyor { ilkOzet = o }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 90) { [weak self] in if let self, t == self.tur { self.birak() } }
        }
    }

    static func yakinSorusu(_ hedef: String) -> String {
"Bu, ekranın bir köşesinin yakından hali. \"\(hedef)\" bu görüntüde tam olarak nerede? Önce her simgenin şekline tek tek bak, listedeki sırasından tahmin etme. Aynı JSON biçimi, kutu BU görüntüdeki yeri. Burada yoksa bulundu=false."
    }
    /// Kutu küçükse bir satır kayabiliyor. İmleç hemen gider, bu arada yakından bakılır, yanlışsa imleç doğru yere kayar.
    private func yakindanBak(_ a: Adim, _ k: Kare, _ g: CGImage) {
        guard min(hedef.width, hedef.height) < 40, max(hedef.width, hedef.height) < 60,
              let y = Ekran.yakin(g, cerceve: k.cerceve, hedef: hedef) else { return }
        let t = tur
        if kontrol == nil { kontrol = try? ClaudeOturumu(model: model) }
        kontrol?.sor(jpeg: y.jpeg, boy: y.boy, metin: Self.yakinSorusu(a.hedef)) { [weak self] s in
            MainActor.assumeIsolated {
                guard let self, t == self.tur, self.durum == .bekliyor, case .success(let d) = s, d.bulundu else { return }
                let yeni = y.ekranda(d.kutu)
                guard !self.hedef.insetBy(dx: -3, dy: -3).contains(CGPoint(x: yeni.midX, y: yeni.midY)) else { return }
                self.hedef = yeni; self.duzeltildi?(yeni)
                self.perde.git(Ekran.cevir(yeni), a.soz)
            }
        }
    }

    /// Kullanıcı bir yere tıkladı (CG koordinatı).
    func tiklandi(_ n: CGPoint) {
        if durum == .bakiyor { if adimNo > 0 { bayat = true }; return }
        guard durum == .bekliyor else { return }
        // Başka yere tıkladıysa artık ihtiyacı yok demektir, imleç gider.
        guard hedef.insetBy(dx: -14, dy: -14).contains(n) else { return birak() }
        if sonAdim || adimNo >= 10 { return sonNot("Tamam, burası.", 1.6) }
        dil.sus(); perde.bekle("Sıradakine bakıyorum"); durum = .bakiyor
        durulunca("Kullanıcı gösterdiğin yere tıkladı. Yeni ekran bu. Aynı soru için sıradaki adım ne?")
    }

    /// "Aşağı kaydır" denildiyse, kaydırma bitince yeniden bakar.
    func kaydirildi() {
        guard durum == .bekliyor, kaydirma else { return }
        sonKaydirma = Date(); let t = tur
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { [weak self] in
            guard let self, t == self.tur, self.durum == .bekliyor, Date().timeIntervalSince(self.sonKaydirma) >= 0.65 else { return }
            if self.adimNo >= 10 { return self.birak() }
            self.dil.sus(); self.perde.bekle("Yeniden bakıyorum"); self.durum = .bakiyor
            self.bak("Kullanıcı kaydırdı. Yeni ekran bu. Aynı soru için sıradaki adım ne?")
        }
    }

    /// Menü ya da sayfa açılıp ekran durana kadar bekler: en az 0,6, en çok 3 saniye.
    private func durulunca(_ metin: String) {
        let t = tur, bas = Date(), ilk = ilkOzet
        Task { @MainActor [weak self] in
            guard let self else { return }
            try? await Task.sleep(nanoseconds: 450_000_000)
            var son = await Ekran.ozet(ekran, yalniz: yalniz), degisti = false
            while t == tur, Date().timeIntervalSince(bas) < 3 {
                try? await Task.sleep(nanoseconds: 180_000_000)
                guard let o = await Ekran.ozet(ekran, yalniz: yalniz), let s = son else { break }
                if let ilk, Ekran.fark(ilk, o) > 0.004 { degisti = true }
                let gecen = Date().timeIntervalSince(bas)
                if Ekran.fark(s, o) < 0.003, degisti || gecen > 1.5 { break }
                son = o
            }
            guard t == tur else { return }
            bak(metin)
        }
    }

    private func sonNot(_ m: String, _ sure: Double = 6) {
        durum = .bos; perde.not(m); tur += 1
        let t = tur
        DispatchQueue.main.asyncAfter(deadline: .now() + sure) { [weak self] in if let self, t == self.tur { self.birak() } }
    }

    func birak() {
        tur += 1; bakis += 1; durum = .bos; hedef = .null
        if let i = izleyici { NSEvent.removeMonitor(i); izleyici = nil }
        if let i = tekerlek { NSEvent.removeMonitor(i); tekerlek = nil }
        claude?.kapat(); claude = nil; kontrol?.kapat(); kontrol = nil; dil.sus()
        perde.kapat(); durumDegisti?(false)
    }
}
