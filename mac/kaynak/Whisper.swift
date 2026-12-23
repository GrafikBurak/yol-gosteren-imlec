import AVFoundation

/// Bilgisayarda kurulu whisper.cpp. Türkçe cümle içindeki İngilizce menü adlarını Apple'ın tanımasından iyi yazıyor.
/// Kurulu değilse uygulama Apple'ın tanımasıyla devam eder. Ses diske yazılmaz, süreçe bellekten verilir.
final class Whisper {
    static let yollar: (cli: String, model: String)? = {
        let fm = FileManager.default
        guard let c = ["/opt/homebrew/bin/whisper-cli", "/usr/local/bin/whisper-cli"].first(where: { fm.isExecutableFile(atPath: $0) }) else { return nil }
        let k = NSHomeDirectory() + "/.cache/whisper-models/"
        let m = ((try? fm.contentsOfDirectory(atPath: k)) ?? []).filter { $0.hasPrefix("ggml-") && $0.hasSuffix(".bin") }.sorted()
        return (m.first { $0.contains("large-v3-turbo") } ?? m.first).map { (c, k + $0) }
    }()

    private let surec = Process(), giris = Pipe(), cikis = Pipe()

    /// Süreç hemen başlar ve modeli yükler, sesi `coz` ile bekler. Böylece konuşma bitince yükleme beklenmez.
    init?() {
        guard let y = Self.yollar else { return nil }
        surec.executableURL = URL(fileURLWithPath: y.cli)
        surec.arguments = ["-m", y.model, "-l", "tr", "-nt", "-np", "-otxt", "-of", "-", "-f", "-"]
        surec.standardInput = giris; surec.standardOutput = cikis; surec.standardError = FileHandle.nullDevice
        signal(SIGPIPE, SIG_IGN)
        do { try surec.run() } catch { return nil }
    }

    /// `pcm`: 16 kHz, tek kanal, 16 bit. Olmazsa nil döner.
    func coz(_ pcm: Data, _ bitince: @escaping (String?) -> Void) {
        let s = surec, g = giris.fileHandleForWriting, c = cikis.fileHandleForReading
        DispatchQueue.global(qos: .userInitiated).async {
            DispatchQueue.global().asyncAfter(deadline: .now() + 6) { if s.isRunning { s.terminate() } }
            try? g.write(contentsOf: Self.wav(pcm)); try? g.close()
            let y = String(decoding: c.readDataToEndOfFile(), as: UTF8.self)
                .split(whereSeparator: \.isNewline).joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
            DispatchQueue.main.async { bitince(y.isEmpty ? nil : y) }
        }
    }
    func kapat() { if surec.isRunning { surec.terminate() } }

    private static func wav(_ p: Data) -> Data {
        var d = Data()
        func u32(_ v: Int) { withUnsafeBytes(of: UInt32(v).littleEndian) { d.append(contentsOf: $0) } }
        func u16(_ v: Int) { withUnsafeBytes(of: UInt16(v).littleEndian) { d.append(contentsOf: $0) } }
        d.append(Data("RIFF".utf8)); u32(36 + p.count); d.append(Data("WAVEfmt ".utf8))
        u32(16); u16(1); u16(1); u32(16000); u32(32000); u16(2); u16(16)
        d.append(Data("data".utf8)); u32(p.count); d.append(p)
        return d
    }
}

/// Mikrofonun biçimini Whisper'ın istediği biçime çevirip biriktirir. Ses iş parçacığından çağrılır.
final class SesTorbasi {
    private let hedef = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 16000, channels: 1, interleaved: true)!
    private let cevirici: AVAudioConverter?
    private let kilit = NSLock()
    private var veri = Data()
    init(_ b: AVAudioFormat) { cevirici = AVAudioConverter(from: b, to: hedef) }
    func ekle(_ b: AVAudioPCMBuffer) {
        let n = AVAudioFrameCount(Double(b.frameLength) * 16000 / b.format.sampleRate) + 64
        guard let cevirici, let c = AVAudioPCMBuffer(pcmFormat: hedef, frameCapacity: n) else { return }
        var verildi = false
        cevirici.convert(to: c, error: nil) { _, d in
            if verildi { d.pointee = .noDataNow; return nil }
            verildi = true; d.pointee = .haveData; return b
        }
        guard c.frameLength > 0, let k = c.int16ChannelData else { return }
        kilit.lock(); veri.append(Data(bytes: k[0], count: Int(c.frameLength) * 2)); kilit.unlock()
    }
    var hepsi: Data { kilit.lock(); defer { kilit.unlock() }; return veri }
}
