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

// The Raycast command passes a pid file so it can toggle the overlay off later.
let pidFile = value(after: "--pid-file")
if let pidFile {
    try? String(getpid()).write(toFile: pidFile, atomically: true, encoding: .utf8)
}
atexit {
    if let path = value(after: "--pid-file") { try? FileManager.default.removeItem(atPath: path) }
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
Trace.mark("app ready")
let controller = OverlayController(config: config)
Trace.mark("layout read")
controller.stateFile = value(after: "--state-file")
controller.requestFile = value(after: "--request-file")
controller.start()
app.run()
