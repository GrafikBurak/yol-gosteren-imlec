import AVFoundation
import Speech

/// Soruyu Türkçe dinler. Destekleyen Mac'te tanıma cihazın içinde yapılır, desteklemeyende Apple'ın sunucusunda.
/// Whisper kuruluysa son yazıyı o verir, Apple yalnız konuşmanın başladığını ve bittiğini anlamak için kalır.
/// Mikrofon yalnız soru kutusu açıkken açılır. Konuşma bitip 1,3 sn sessizlik olunca soru kendiliğinden gider.
final class Kulak {
    static let sessizlik = 1.3, enCokBekle = 8.0
    private let tanici = SFSpeechRecognizer(locale: Locale(identifier: "tr-TR"))
    private var motor: AVAudioEngine?
    private var istek: SFSpeechAudioBufferRecognitionRequest?
    private var gorev: SFSpeechRecognitionTask?
    private var sayac: Timer?
    private var metin = "", tur = 0
    private var whisper: Whisper?, torba: SesTorbasi?
    var duyuldu: ((String?) -> Void)?      // konuşurken; Whisper varsa nil gelir, çünkü geçici tahmin yanıltıyor
    var ceviriyor: (() -> Void)?           // konuşma bitti, Whisper yazıyor
    var bitti: ((String) -> Void)?         // sessizlik gelince
    var olmadi: ((String) -> Void)?        // izin yok, mikrofon yok, ses gelmedi
    var acik: Bool { motor != nil }

    static func izinIste() {
        if SFSpeechRecognizer.authorizationStatus() == .notDetermined { SFSpeechRecognizer.requestAuthorization { _ in } }
        if AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined { AVCaptureDevice.requestAccess(for: .audio) { _ in } }
    }

    func hazirIstek(_ r: SFSpeechRecognitionRequest) {
        r.shouldReportPartialResults = true
        r.requiresOnDeviceRecognition = tanici?.supportsOnDeviceRecognition ?? false
        r.contextualStrings = ["Word", "Excel", "Premiere", "Photoshop", "Pages", "Chrome", "Claude", "ChatGPT", "PDF", "timeline", "jilet", "sayfa numarası"]
    }

    func basla() {
        dur()
        guard SFSpeechRecognizer.authorizationStatus() == .authorized, AVCaptureDevice.authorizationStatus(for: .audio) == .authorized else {
            Self.izinIste(); olmadi?("Mikrofon izni yok, yazarak sor"); return
        }
        guard let tanici, tanici.isAvailable else { olmadi?("Ses tanıma şu an kapalı, yazarak sor"); return }
        let m = AVAudioEngine(), i = SFSpeechAudioBufferRecognitionRequest()
        hazirIstek(i)
        let bicim = m.inputNode.outputFormat(forBus: 0)
        guard bicim.sampleRate > 0, bicim.channelCount > 0 else { olmadi?("Mikrofon bulunamadı, yazarak sor"); return }
        whisper = Whisper()
        let t0 = whisper == nil ? nil : SesTorbasi(bicim); torba = t0
        m.inputNode.installTap(onBus: 0, bufferSize: 1024, format: bicim) { b, _ in i.append(b); t0?.ekle(b) }
        do { m.prepare(); try m.start() } catch { m.inputNode.removeTap(onBus: 0); dur(); olmadi?("Mikrofon açılamadı, yazarak sor"); return }
        motor = m; istek = i; metin = ""; tur += 1
        let t = tur
        gorev = tanici.recognitionTask(with: i) { [weak self] s, h in
            let y = s?.bestTranscription.formattedString, son = s?.isFinal ?? false
            DispatchQueue.main.async {
                guard let self, t == self.tur else { return }
                if let y, !y.isEmpty, y != self.metin { self.metin = y; self.duyuldu?(self.whisper == nil ? y : nil); self.kur(Self.sessizlik) }
                if son || h != nil { self.tamam() }
            }
        }
        kur(Self.enCokBekle)
    }
    private func kur(_ s: Double) {
        sayac?.invalidate()
        sayac = Timer.scheduledTimer(withTimeInterval: s, repeats: false) { [weak self] _ in self?.tamam() }
    }
    private func tamam() {
        guard acik else { return }
        let y = metin
        guard !y.isEmpty else { dur(); olmadi?("Duyamadım, yazarak sor"); return }
        guard let w = whisper, let ses = torba?.hepsi else { dur(); bitti?(y); return }
        mikrofonuKapat(); ceviriyor?()
        let t = tur
        w.coz(ses) { [weak self] m in
            guard let self, t == self.tur else { return }
            self.dur(); self.bitti?(m ?? y)          // Whisper cevap vermezse Apple'ın yazdığı kalır
        }
    }
    /// Sessizliği beklemeden bitirir. Zaten yazıya çevriliyorsa bekletir, henüz konuşulmadıysa false.
    func simdiBitir() -> Bool { if !acik, whisper != nil { return true }; guard acik, !metin.isEmpty else { return false }; tamam(); return true }
    func dur() { mikrofonuKapat(); whisper?.kapat(); whisper = nil; torba = nil }
    private func mikrofonuKapat() {
        tur += 1; sayac?.invalidate(); sayac = nil
        motor?.inputNode.removeTap(onBus: 0); motor?.stop(); motor = nil
        istek?.endAudio(); istek = nil; gorev?.cancel(); gorev = nil
    }

    /// Ölçüm için: ses dosyasını mikrofondan geliyormuş gibi parça parça torbaya koyup Whisper'a verir.
    func dosyaWhisper(_ yol: String, _ bitince: @escaping (String) -> Void) {
        guard let w = Whisper(), let f = try? AVAudioFile(forReading: URL(fileURLWithPath: yol)) else { return bitince("whisper yok") }
        whisper = w
        let t = SesTorbasi(f.processingFormat)
        while f.framePosition < f.length, let b = AVAudioPCMBuffer(pcmFormat: f.processingFormat, frameCapacity: 1024), (try? f.read(into: b)) != nil, b.frameLength > 0 { t.ekle(b) }
        w.coz(t.hepsi) { bitince($0 ?? "boş") }
    }
    /// Ölçüm için: ses dosyasını aynı ayarla Apple'ın tanımasıyla yazıya çevirir.
    func dosya(_ yol: String, _ bitince: @escaping (String) -> Void) {
        let i = SFSpeechURLRecognitionRequest(url: URL(fileURLWithPath: yol)); hazirIstek(i)
        gorev = tanici?.recognitionTask(with: i) { s, h in
            if let s, s.isFinal { bitince(s.bestTranscription.formattedString) } else if let h { bitince("HATA " + h.localizedDescription) }
        }
    }
}
