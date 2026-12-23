import AppKit

// Normal açılış uygulamayı başlatır. Diğerleri yalnız ölçüm içindir (Olcum.swift).
let arg = CommandLine.arguments
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
if arg.count > 1, ["--olc", "--sira", "--yakin", "--cek", "--dinle", "--canli", "--adimli", "--tanit"].contains(arg[1]) {
    MainActor.assumeIsolated { Olcum.baslat(Array(arg.dropFirst())) }
    app.run()
} else {
    let u = MainActor.assumeIsolated { Uygulama() }
    app.delegate = u
    withExtendedLifetime(u) { app.run() }
}
