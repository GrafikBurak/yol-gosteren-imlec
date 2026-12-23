import AVFoundation

/// Gösterirken cümleyi Mac'in Türkçe sesiyle söyler. İnternet kullanmaz.
final class Dil {
    var acik = true
    private let s = AVSpeechSynthesizer()
    /// Yüklü Türkçe seslerin en kalitelisi. Sistem Ayarları'ndan daha iyi bir ses indirilirse kendiliğinden ona geçer.
    static var ses: AVSpeechSynthesisVoice? {
        AVSpeechSynthesisVoice.speechVoices().filter { $0.language == "tr-TR" }.max { $0.quality.rawValue < $1.quality.rawValue }
    }
    func soyle(_ m: String) {
        guard acik, !m.isEmpty, let v = Self.ses else { return }
        sus(); let u = AVSpeechUtterance(string: m); u.voice = v; u.rate = 0.52; s.speak(u)
    }
    func sus() { if s.isSpeaking { s.stopSpeaking(at: .immediate) } }
}
