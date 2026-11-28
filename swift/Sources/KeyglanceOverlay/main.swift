import AppKit
import SwiftUI

// keyglance-overlay
//
//   keyglance-overlay --config '<json>'           show the floating overlay
//   keyglance-overlay --config '<json>' --snapshot out.png [--layer shift|option]
//                                                  render a PNG (README screenshots, testing)
//   keyglance-overlay --icon out.png              render the extension icon
//   keyglance-overlay --list-layouts              print installed layouts as JSON

let args = CommandLine.arguments
Trace.mark("main")
let config = Config.parse(args)

func value(after flag: String) -> String? {
    guard let i = args.firstIndex(of: flag), i + 1 < args.count else { return nil }
    return args[i + 1]
}

@MainActor func writePNG<V: View>(_ view: V, to path: String, scale: CGFloat = 2) {
    let renderer = ImageRenderer(content: view)
    renderer.scale = scale
    guard let image = renderer.nsImage,
          let tiff = image.tiffRepresentation,
          let rep = NSBitmapImageRep(data: tiff),
          let png = rep.representation(using: .png, properties: [:]) else {
        FileHandle.standardError.write("failed to render \(path)\n".data(using: .utf8)!)
        exit(1)
    }
    try? png.write(to: URL(fileURLWithPath: path))
}

if args.contains("--list-layouts") {
    let items = LayoutReader.installedLayouts().map { ["id": $0.id, "name": $0.name] }
    let data = try JSONSerialization.data(withJSONObject: items, options: [.prettyPrinted, .sortedKeys])
    print(String(data: data, encoding: .utf8)!)
    exit(0)
}

if let path = value(after: "--icon") {
    MainActor.assumeIsolated { writePNG(AppIcon().frame(width: 512, height: 512), to: path, scale: 1) }
    exit(0)
}

if let path = value(after: "--snapshot") {
    let state = OverlayState(layout: LayoutReader.read(layoutId: config.layoutId, physicalOverride: config.physical))
    state.appeared = true
    state.progress = 0.62
    state.practice = config.practice
    if config.practice {
        state.text = "the quick brown fox"
        state.pressed = [2, 49]
        state.keystrokes = 19
        state.wpm = 38
    }
    switch value(after: "--layer") {
    case "shift": state.shift = true
    case "option": state.option = true
    default: break
    }
    MainActor.assumeIsolated {
        writePNG(OverlayView(state: state, config: config, theme: Theme.named(config.theme), snapshot: true), to: path)
    }
    exit(0)
}

// Signals are installed before anything else: another press can signal us (SIGUSR2) while we're still
// starting up, and an unhandled SIGUSR2 would kill the process. Signals that arrive before the run loop
// starts are queued by the dispatch sources and handled once the overlay is ready.
// SIGUSR2: show/hide (sent by the Raycast command). SIGUSR1: flip the Typing switch. SIGTERM: quit.
var controller: OverlayController?
var signalSources: [DispatchSourceSignal] = []
let isOverlayRun = !args.contains("--list-layouts") && value(after: "--icon") == nil && value(after: "--snapshot") == nil
if isOverlayRun {
    func handle(_ sig: Int32, _ handler: @escaping (OverlayController) -> Void) {
        signal(sig, SIG_IGN)
        let source = DispatchSource.makeSignalSource(signal: sig, queue: .main)
        source.setEventHandler {
            if let controller { handler(controller) } else if sig == SIGTERM { exit(0) }
        }
        source.resume()
        signalSources.append(source)
    }
    handle(SIGUSR2) { $0.toggleFromRequest() }
    handle(SIGUSR1) { $0.flipPadFromSignal() }
    handle(SIGTERM) { $0.quitFromSignal() }
}

// The Raycast command passes a pid file so it can signal the overlay later.
let pidFile = value(after: "--pid-file")
var instanceLock: Int32 = -1

if let pidFile {
    // Single instance: whoever holds the lock is *the* overlay. The kernel releases the lock when that
    // process dies, so a crash can never leave it stuck. A second copy (e.g. two quick presses during a
    // cold start) hands its press to the running one and quits.
    instanceLock = open(pidFile + ".lock", O_CREAT | O_RDWR, 0o644)
    if instanceLock >= 0 && flock(instanceLock, LOCK_EX | LOCK_NB) != 0 {
        // The running copy may have only just started; give it a moment to write its pid.
        for _ in 0..<40 {
            if let text = try? String(contentsOfFile: pidFile, encoding: .utf8),
               let other = Int32(text.trimmingCharacters(in: .whitespacesAndNewlines)), other > 0, other != getpid() {
                kill(other, SIGUSR2)
                break
            }
            usleep(10_000)
        }
        exit(0)
    }
    try? String(getpid()).write(toFile: pidFile, atomically: true, encoding: .utf8)
}

atexit {
    // Only remove the pid file if it still names us; a newer instance may already own it.
    guard let path = value(after: "--pid-file"),
          let text = try? String(contentsOfFile: path, encoding: .utf8),
          text.trimmingCharacters(in: .whitespacesAndNewlines) == String(getpid()) else { return }
    try? FileManager.default.removeItem(atPath: path)
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
Trace.mark("app ready")
let overlay = OverlayController(config: config)
Trace.mark("layout read")
overlay.stateFile = value(after: "--state-file")
overlay.requestFile = value(after: "--request-file")
controller = overlay
overlay.start()
app.run()
