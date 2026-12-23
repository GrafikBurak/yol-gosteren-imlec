import AppKit

private let mavi = NSColor(srgbRed: 0.20, green: 0.62, blue: 1, alpha: 1)

/// Bütün ekranların üstünde duran, tıklamayı alta geçiren saydam katman. İkinci imleç, halka ve yazı burada çizilir.
final class Perde {
    private var paneller: [(NSScreen, NSPanel)] = []
    private let imlec = CAShapeLayer(), halka = CAShapeLayer()
    private let balon = CALayer(), yazi = CALayer()
    private(set) var yer = CGPoint.zero      // AppKit genel koordinatı
    private(set) var acik = false

    init() {
        let y = CGMutablePath()              // ok ucu (0,0), gövde aşağı doğru
        for (i, n) in [(0, 0), (0, -25), (6.2, -19.6), (10.2, -28.6), (14.6, -26.7), (10.7, -17.9), (18.6, -17.6)].enumerated() {
            let p = CGPoint(x: Double(n.0), y: Double(n.1)); i == 0 ? y.move(to: p) : y.addLine(to: p)
        }
        y.closeSubpath()
        imlec.path = y; imlec.fillColor = mavi.cgColor; imlec.strokeColor = NSColor.white.cgColor
        imlec.lineWidth = 2; imlec.lineJoin = .round
        imlec.shadowColor = mavi.cgColor; imlec.shadowOpacity = 0.9; imlec.shadowRadius = 9; imlec.shadowOffset = .zero
        imlec.transform = CATransform3DMakeScale(1.35, 1.35, 1)
        halka.fillColor = mavi.withAlphaComponent(0.10).cgColor; halka.strokeColor = mavi.cgColor; halka.lineWidth = 4; halka.lineCap = .round
        halka.shadowColor = mavi.cgColor; halka.shadowOpacity = 0.8; halka.shadowRadius = 8; halka.shadowOffset = .zero
        balon.backgroundColor = NSColor(white: 0.07, alpha: 0.95).cgColor; balon.cornerRadius = 12
        balon.borderColor = mavi.withAlphaComponent(0.7).cgColor; balon.borderWidth = 1.5
        balon.addSublayer(yazi)
    }

    private func kur() {
        guard paneller.map({ $0.0.frame }) != NSScreen.screens.map({ $0.frame }) else { return }
        paneller.forEach { $0.1.orderOut(nil) }
        paneller = NSScreen.screens.map { s in
            let p = NSPanel(contentRect: s.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            p.isOpaque = false; p.backgroundColor = .clear; p.hasShadow = false; p.ignoresMouseEvents = true
            p.level = .screenSaver; p.hidesOnDeactivate = false; p.isReleasedWhenClosed = false
            p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
            let v = NSView(frame: CGRect(origin: .zero, size: s.frame.size)); v.wantsLayer = true
            p.contentView = v; p.setFrame(s.frame, display: false)
            return (s, p)
        }
    }

    /// Katmanları noktanın bulunduğu ekrana taşır, o ekranın köşesini döndürür.
    private func ekranSec(_ n: CGPoint) -> CGRect {
        guard let (s, p) = paneller.first(where: { NSMouseInRect(n, $0.0.frame, false) }) ?? paneller.first, let k = p.contentView?.layer else { return .zero }
        if imlec.superlayer !== k { [halka, imlec, balon].forEach { $0.removeFromSuperlayer(); $0.contentsScale = s.backingScaleFactor; k.addSublayer($0) } }
        yazi.contentsScale = s.backingScaleFactor
        return s.frame
    }
    private func aninda(_ i: () -> Void) { CATransaction.begin(); CATransaction.setDisableActions(true); i(); CATransaction.commit() }

    /// İkinci imleci gerçek imlecin yanında çıkarır.
    func ac(_ n: CGPoint, _ metin: String) {
        kur(); paneller.forEach { $0.1.orderFrontRegardless() }
        acik = true
        yer = n
        let e = ekranSec(n)
        aninda {
            halka.isHidden = true; imlec.isHidden = false
            imlec.position = CGPoint(x: n.x - e.minX, y: n.y - e.minY)
        }
        soyle(metin, yaninda: CGRect(x: n.x, y: n.y - 38, width: 26, height: 38))
        let a = CABasicAnimation(keyPath: "opacity"); a.fromValue = 1; a.toValue = 0.45; a.duration = 0.55
        a.autoreverses = true; a.repeatCount = .infinity
        imlec.add(a, forKey: "dusun")
    }

    /// Bakarken: halkayı kaldırır, imleç olduğu yerde nefes alır.
    func bekle(_ metin: String) { ac(yer, metin) }

    /// İmleci hedefe kaydırır, sonra hedefi daire içine alır. `hedef` AppKit genel koordinatında.
    func git(_ hedef: CGRect, _ metin: String, varinca: @escaping () -> Void = {}) {
        let e = ekranSec(CGPoint(x: hedef.midX, y: hedef.midY))
        let h = hedef.offsetBy(dx: -e.minX, dy: -e.minY)
        let bas = CGPoint(x: yer.x - e.minX, y: yer.y - e.minY)
        // Ok ucu hedefin sağ alt kenarında durur ki yazıyı kapatmasın.
        let son = CGPoint(x: h.midX + min(h.width * 0.42, 70), y: h.minY + min(h.height * 0.12, 6))
        let uzaklik = hypot(son.x - bas.x, son.y - bas.y)
        let sure = min(1.25, max(0.55, 0.45 + Double(uzaklik) / 1900))
        let yol = CGMutablePath(); yol.move(to: bas)
        let dik = CGPoint(x: -(son.y - bas.y), y: son.x - bas.x), kavis = CGFloat(0.16)
        yol.addQuadCurve(to: son, control: CGPoint(x: (bas.x + son.x) / 2 + dik.x * kavis, y: (bas.y + son.y) / 2 + dik.y * kavis))
        yer = CGPoint(x: son.x + e.minX, y: son.y + e.minY)
        imlec.removeAnimation(forKey: "dusun")
        aninda { imlec.isHidden = false; imlec.position = son; balon.isHidden = true; halka.isHidden = true }
        let k = CAKeyframeAnimation(keyPath: "position"); k.path = yol; k.duration = sure
        k.timingFunction = CAMediaTimingFunction(controlPoints: 0.45, 0, 0.15, 1); k.calculationMode = .paced
        imlec.add(k, forKey: "git")
        DispatchQueue.main.asyncAfter(deadline: .now() + sure * 0.92) { [weak self] in
            guard let self, self.acik, self.yer == CGPoint(x: son.x + e.minX, y: son.y + e.minY) else { return }
            self.dairele(h); self.soyle(metin, yaninda: hedef); varinca()
        }
    }

    private func dairele(_ h: CGRect) {
        let pay: CGFloat = 9
        var r = h.insetBy(dx: -pay, dy: -pay)
        if r.width < 44 { r = r.insetBy(dx: (r.width - 44) / 2, dy: 0) }
        if r.height < 44 { r = r.insetBy(dx: 0, dy: (r.height - 44) / 2) }
        let kose = min(r.width, r.height) / 2
        aninda { halka.isHidden = false; halka.path = CGPath(roundedRect: r, cornerWidth: kose, cornerHeight: kose, transform: nil); halka.strokeEnd = 1 }
        let c = CABasicAnimation(keyPath: "strokeEnd"); c.fromValue = 0; c.toValue = 1; c.duration = 0.4
        c.timingFunction = CAMediaTimingFunction(name: .easeOut); halka.add(c, forKey: "ciz")
        let n = CABasicAnimation(keyPath: "lineWidth"); n.fromValue = 4; n.toValue = 6.5; n.duration = 0.7
        n.beginTime = CACurrentMediaTime() + 0.4; n.autoreverses = true; n.repeatCount = .infinity; halka.add(n, forKey: "nabiz")
    }

    private func soyle(_ metin: String, yaninda r: CGRect) {
        guard !metin.isEmpty else { aninda { balon.isHidden = true }; return }
        let e = ekranSec(CGPoint(x: r.midX, y: r.midY))
        let s = NSAttributedString(string: metin, attributes: [.font: NSFont.systemFont(ofSize: 17, weight: .semibold), .foregroundColor: NSColor.white])
        let b = s.boundingRect(with: CGSize(width: 330, height: 400), options: [.usesLineFragmentOrigin, .usesFontLeading])
        let w = ceil(b.width) + 30, h = ceil(b.height) + 20
        let k = r.offsetBy(dx: -e.minX, dy: -e.minY)
        var x = k.midX + 26, y = k.minY - h - 40            // önce hedefin altı
        if y < 12 { y = k.maxY + 28 }                       // sığmazsa üstü
        x = min(max(12, x), e.width - w - 12); y = min(max(12, y), e.height - h - 40)
        aninda {
            balon.isHidden = false; balon.frame = CGRect(x: x, y: y, width: w, height: h)
            let t = CGSize(width: w - 28, height: h - 20)
            // CATextLayer uzun cümleyi kaydırmayıp kesiyordu, yazıyı kendimiz çiziyoruz.
            yazi.contents = NSImage(size: t, flipped: false) { s.draw(with: $0, options: [.usesLineFragmentOrigin, .usesFontLeading]); return true }
                .layerContents(forContentsScale: yazi.contentsScale)
            yazi.frame = CGRect(origin: CGPoint(x: 15, y: 10), size: t)
        }
        let a = CABasicAnimation(keyPath: "opacity"); a.fromValue = 0; a.toValue = 1; a.duration = 0.2; balon.add(a, forKey: "gel")
    }

    func not(_ metin: String) {
        imlec.removeAnimation(forKey: "dusun"); aninda { halka.isHidden = true }
        soyle(metin, yaninda: CGRect(x: yer.x, y: yer.y - 38, width: 26, height: 38))
    }

    func kapat() {
        acik = false
        imlec.removeAllAnimations(); halka.removeAllAnimations()
        paneller.forEach { $0.1.orderOut(nil) }
    }
}
