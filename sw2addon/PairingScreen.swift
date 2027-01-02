// The Switch 2 controller screen, laid out like the console's own controller menu: title and line on top, the players in the middle, the button hints below.
// Two pages: the players with how to pair, and a button tester that draws the controller and lights what is pressed. All drawings are our own.
import SwiftUI
import UIKit

private enum PairStatus: Int32 { case off, starting, noBluetooth, denied, searching, connecting }   // Addon.m dm_sw2_status

private struct Pad: Identifiable, Equatable {
    let id: Int, kind: Int, player: Int, name: String
    var buttons: UInt32 = 0, axis: [CGFloat] = [0, 0, 0, 0]
}

private enum Look {   // the console's dark theme
    static let back = Color(red: 0.176, green: 0.176, blue: 0.176), panel = Color(white: 0.235), line = Color(white: 0.82), soft = Color(white: 0.66)
    static let light = Color(red: 0, green: 0.86, blue: 0.79), led = Color(red: 0.49, green: 0.95, blue: 0.2)
}

// ---- the buttons of each controller, in the 360 x 240 space the controllers are drawn in ----
private struct Key { let bit: UInt32, name: String, mark: String, x, y, w, h: CGFloat; var round = true }
private func keys(_ kind: Int) -> [Key] {
    func k(_ bit: UInt32, _ name: String, _ mark: String, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat = 20, _ h: CGFloat = 20, _ round: Bool = true) -> Key { Key(bit: bit, name: name, mark: mark, x: x, y: y, w: w, h: h, round: round) }
    if kind == 0 {
        return [k(0x800000, "ZL", "ZL", 100, 14, 66, 17), k(0x80, "ZR", "ZR", 260, 14, 66, 17), k(0x400000, "L", "L", 96, 34, 76, 14), k(0x40, "R", "R", 264, 34, 76, 14),
                k(0x100, "Minus", "−", 146, 64, 15, 15), k(0x200, "Plus", "+", 214, 64, 15, 15), k(0x2000, "Capture", "", 158, 88, 13, 13, false), k(0x1000, "Home", "⌂", 206, 86, 15, 15), k(0x4000, "C", "C", 194, 105, 13, 13, false),
                k(0x2, "X", "X", 266, 62), k(0x4, "B", "B", 266, 104), k(0x1, "Y", "Y", 245, 83), k(0x8, "A", "A", 287, 83),
                k(0x20000, "Up", "▲", 140, 112, 17, 17, false), k(0x10000, "Down", "▼", 140, 146, 17, 17, false), k(0x80000, "Left", "◀", 123, 129, 17, 17, false), k(0x40000, "Right", "▶", 157, 129, 17, 17, false),
                k(0x800, "Left stick press", "", 94, 83, 42, 42), k(0x400, "Right stick press", "", 220, 129, 42, 42), k(0x2000000, "GL", "GL", 46, 176, 26, 15), k(0x1000000, "GR", "GR", 314, 176, 26, 15)]
    }
    let left = [k(0x800000, "ZL", "ZL", 128, 12, 54, 15), k(0x400000, "L", "L", 128, 30, 60, 12), k(0x100, "Minus", "−", 148, 51, 14, 14), k(0x800, "Left stick press", "", 126, 84, 38, 38),
                k(0x20000, "Up", "▲", 126, 124, 17, 17), k(0x10000, "Down", "▼", 126, 160, 17, 17), k(0x80000, "Left", "◀", 108, 142, 17, 17), k(0x40000, "Right", "▶", 144, 142, 17, 17), k(0x2000, "Capture", "", 146, 188, 13, 13, false),
                k(0x200000, "Left SL", "SL", 170, 90, 15, 30), k(0x100000, "Left SR", "SR", 170, 160, 15, 30)]
    let right = [k(0x80, "ZR", "ZR", 232, 12, 54, 15), k(0x40, "R", "R", 232, 30, 60, 12), k(0x200, "Plus", "+", 212, 51, 14, 14), k(0x2, "X", "X", 234, 66, 18, 18), k(0x4, "B", "B", 234, 104, 18, 18), k(0x1, "Y", "Y", 215, 85, 18, 18), k(0x8, "A", "A", 253, 85, 18, 18),
                 k(0x400, "Right stick press", "", 234, 143, 38, 38), k(0x1000, "Home", "⌂", 214, 184, 14, 14), k(0x4000, "C", "C", 214, 204, 13, 13, false),
                 k(0x20, "Right SL", "SL", 190, 160, 15, 30), k(0x10, "Right SR", "SR", 190, 90, 15, 30)]
    return kind == 1 ? left + right : kind == 2 ? left : right
}

private struct ControllerArt: View {
    let pad: Pad
    var tested: UInt32 = 0
    var marks = true

    private func proBody() -> Path {
        Path { p in
            p.move(to: .init(x: 92, y: 42)); p.addQuadCurve(to: .init(x: 268, y: 42), control: .init(x: 180, y: 34))
            p.addCurve(to: .init(x: 348, y: 176), control1: .init(x: 318, y: 42), control2: .init(x: 336, y: 112))
            p.addCurve(to: .init(x: 296, y: 206), control1: .init(x: 356, y: 226), control2: .init(x: 318, y: 236))
            p.addCurve(to: .init(x: 246, y: 166), control1: .init(x: 282, y: 184), control2: .init(x: 274, y: 166)); p.addLine(to: .init(x: 114, y: 166))
            p.addCurve(to: .init(x: 64, y: 206), control1: .init(x: 86, y: 166), control2: .init(x: 78, y: 184))
            p.addCurve(to: .init(x: 12, y: 176), control1: .init(x: 42, y: 236), control2: .init(x: 4, y: 226))
            p.addCurve(to: .init(x: 92, y: 42), control1: .init(x: 24, y: 112), control2: .init(x: 42, y: 42)); p.closeSubpath()
        }
    }
    private func half(_ r: CGRect, left: Bool) -> Path {
        Path(roundedRect: r, cornerRadii: left ? .init(topLeading: 34, bottomLeading: 34, bottomTrailing: 8, topTrailing: 8) : .init(topLeading: 8, bottomLeading: 8, bottomTrailing: 34, topTrailing: 34))
    }

    var body: some View {
        Canvas { c, size in
            let k = min(size.width / 360, size.height / 240), aside: CGFloat = pad.kind == 2 ? 48 : pad.kind == 3 ? -48 : 0   // one Joy-Con: in the middle
            c.translateBy(x: (size.width - 360 * k) / 2 + aside * k, y: (size.height - 240 * k) / 2); c.scaleBy(x: k, y: k)
            let shell = GraphicsContext.Shading.linearGradient(Gradient(colors: [Color(white: 0.17), Color(white: 0.09)]), startPoint: .init(x: 0, y: 30), endPoint: .init(x: 0, y: 225))
            let all = keys(pad.kind)
            func draw(_ b: Key) {
                let on = pad.buttons & b.bit != 0, was = tested & b.bit != 0
                let r = CGRect(x: b.x - b.w / 2, y: b.y - b.h / 2, width: b.w, height: b.h), shape = Path(roundedRect: r, cornerRadius: b.round ? min(b.w, b.h) / 2 : 3)
                if on { var g = c; g.addFilter(.shadow(color: Look.light, radius: 7)); g.fill(shape, with: .color(Look.light)) } else { c.fill(shape, with: .color(Color(white: 0.27))) }
                c.stroke(shape, with: .color(was ? Look.light : Color(white: 0.42)), lineWidth: was ? 1.8 : 1)
                if marks && !b.mark.isEmpty { c.draw(Text(b.mark).font(.system(size: min(b.h * 0.62, 11), weight: .bold)).foregroundStyle(on ? .black : .white), at: .init(x: b.x, y: b.y)) }
            }
            for b in all where b.y < 40 { draw(b) }   // the shoulder buttons sit behind the shell
            if pad.kind == 0 {
                c.fill(proBody(), with: shell); c.stroke(proBody(), with: .color(Color(white: 0.5)), lineWidth: 1.5)
            } else {
                if pad.kind != 3 { let p = half(.init(x: 90, y: 38, width: 74, height: 190), left: true); c.fill(p, with: shell); c.stroke(p, with: .color(Color(red: 0.25, green: 0.72, blue: 0.95)), lineWidth: 2.5) }
                if pad.kind != 2 { let p = half(.init(x: 196, y: 38, width: 74, height: 190), left: false); c.fill(p, with: shell); c.stroke(p, with: .color(Color(red: 1, green: 0.42, blue: 0.36)), lineWidth: 2.5) }
            }
            for b in all where b.y >= 40 && !b.name.hasSuffix("stick press") { draw(b) }
            for b in all where b.name.hasSuffix("stick press") {
                let i = b.bit == 0x800 ? 0 : 2, on = pad.buttons & b.bit != 0, r = b.w / 2
                let x = b.x + pad.axis[i] * r * 0.45, y = b.y - pad.axis[i + 1] * r * 0.45, moved = abs(pad.axis[i]) + abs(pad.axis[i + 1]) > 0.02
                func ring(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) -> Path { Path(ellipseIn: .init(x: x - r, y: y - r, width: r * 2, height: r * 2)) }
                c.fill(ring(b.x, b.y, r), with: .color(Color(white: 0.05))); c.stroke(ring(b.x, b.y, r), with: .color(tested & b.bit != 0 ? Look.light : Color(white: 0.42)), lineWidth: 1.8)
                c.fill(ring(x, y, r * 0.68), with: .color(on ? Look.light : Color(white: 0.3))); c.stroke(ring(x, y, r * 0.68), with: .color(moved ? Look.light : Color(white: 0.5)), lineWidth: 1.5)
            }
        }
        .aspectRatio(1.5, contentMode: .fit)
        .accessibilityElement().accessibilityLabel(pad.name)
        .accessibilityValue(all(pressedIn: pad).joined(separator: ", "))
    }
    private func all(pressedIn p: Pad) -> [String] { keys(p.kind).filter { p.buttons & $0.bit != 0 }.map(\.name) }
}

// The player lights of a controller (Switch order)
private struct Lights: View {
    let player: Int?
    private static let on: [[Bool]] = [0x1, 0x3, 0x7, 0xF, 0x9, 0x5, 0xD, 0x6].map { v in (0..<4).map { v & 1 << $0 != 0 } }
    var body: some View {
        HStack(spacing: 6) { ForEach(0..<4, id: \.self) { i in
            let lit = player.map { Self.on[$0 & 7][i] } ?? false
            RoundedRectangle(cornerRadius: 1.5).fill(lit ? Look.led : Color(white: 0.36)).frame(width: 9, height: 9).shadow(color: lit ? Look.led : .clear, radius: 4)
        } }.accessibilityHidden(true)
    }
}

struct PairingScreen: View {
    let done: () -> Void
    @State private var status = PairStatus.off
    @State private var pads: [Pad] = []
    @State private var tested: [Int: UInt32] = [:]
    @State private var testing = false
    @State private var chosen = 0
    @AppStorage("sw2.twoPlayers") private var two = false
    @State private var joycon = false
    @State private var unavailable = false
    @State private var pulse = false
    @Environment(\.accessibilityReduceMotion) private var still

    private func start() {
        if let m = gameMenuModel, let s = m.settings.first(where: { $0.env == "DM_SW2" }) { m.choose(s, "1") }   // on for the next starts too
        unavailable = !dm_sw2_pair()
        poll()
    }
    private func poll() {
        let now = PairStatus(rawValue: dm_sw2_status()) ?? .off
        if now != status { status = now }
        var list: [Pad] = []
        while let name = dm_sw2_pad_name(Int32(list.count)) {
            let i = Int32(list.count), p = Int(dm_sw2_pad_player(i))
            list.append(Pad(id: list.count, kind: Int(dm_sw2_pad_kind(i)), player: p, name: String(cString: name), buttons: dm_sw2_pad_buttons(i), axis: (0..<4).map { CGFloat(dm_sw2_pad_axis(i, $0)) }))
        }
        list = list.sorted { $0.player < $1.player }.enumerated().map { Pad(id: $0, kind: $1.kind, player: $1.player, name: $1.name, buttons: $1.buttons, axis: $1.axis) }
        if list.map(\.kind) != pads.map(\.kind) { tested = [:]; chosen = min(chosen, max(0, list.count - 1)) }
        if list.isEmpty && testing { testing = false }
        for p in list where testing && p.buttons & ~(tested[p.id] ?? 0) != 0 { tested[p.id, default: 0] |= p.buttons }
        if list != pads { pads = list }
        if two { dm_sw2_share(true) }   // at once, so a second Joy-Con never joins the first
    }
    private func choose(_ v: Bool) {
        two = v; UserDefaults.standard.set(v, forKey: "sw2.twoPlayers"); dm_sw2_share(v)
        if v { setenv("DM_PAD_MERGE", "0", 1); UserDefaults.standard.set("0", forKey: "launcher.DM_PAD_MERGE") }   // every controller its own player
        poll()
    }

    var body: some View {
        GeometryReader { g in
            let wide = g.size.width > g.size.height
            VStack(spacing: 0) {
                header
                Group { if testing, pads.indices.contains(chosen) { tester(pads[chosen], wide) } else { players(wide) } }.frame(maxWidth: .infinity, maxHeight: .infinity)
                footer
            }
        }
        .background(Look.back.ignoresSafeArea())
        .foregroundStyle(.white)
        .preferredColorScheme(.dark)
        .onAppear { dm_sw2_hold(true); if !still { withAnimation(.easeInOut(duration: 0.9).repeatForever()) { pulse = true } } }
        .onDisappear { dm_sw2_hold(false) }
        .onReceive(NotificationCenter.default.publisher(for: Self.openTester)) { _ in testing = true }
        .task {
            if gameMenuModel?.values["DM_SW2"] == "1" { start() }   // already turned on: no need to ask again
            while !Task.isCancelled { poll(); try? await Task.sleep(for: .milliseconds(16)) }
        }
    }

    fileprivate static let openTester = Notification.Name("sw2.tester")
    // MARK: Frame of the console's menus

    private var header: some View {
        VStack(spacing: 0) {
            HStack(spacing: 14) {
                Image(systemName: "gamecontroller.fill").font(.title3).accessibilityHidden(true)
                Text(testing ? "Test Controller Buttons" : "Controllers").font(.title2.weight(.medium)).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
            }.padding(.horizontal, 20).frame(height: 58)
            Rectangle().fill(Look.line).frame(height: 1).padding(.horizontal, 14)
        }
    }
    private var footer: some View {
        VStack(spacing: 0) {
            Rectangle().fill(Look.line).frame(height: 1).padding(.horizontal, 14)
            HStack(spacing: 22) {
                Lights(player: pads.first?.player)
                Spacer(minLength: 0)
                if testing {
                    hint("arrow.counterclockwise", "Reset") { tested = [:] }
                    hint("chevron.backward", "Back") { testing = false }
                } else {
                    if !pads.isEmpty { hint("dot.circle.and.hand.point.up.left.fill", "Test Buttons") { tested = [:]; testing = true } }
                    hint("xmark", "Close", done)
                }
            }.padding(.horizontal, 20).frame(height: 58)
        }
    }
    private func hint(_ icon: String, _ text: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) { Image(systemName: icon).font(.caption.weight(.bold)).foregroundStyle(Look.back).frame(width: 24, height: 24).background(.white, in: .circle); Text(text).font(.body) }
                .frame(minHeight: 44).contentShape(.rect)
        }.buttonStyle(.plain)
    }

    // MARK: Players

    private var message: (title: String, detail: String) {
        if unavailable { return ("Bluetooth is not available.", "This copy of the game was installed without Bluetooth support.") }
        switch status {
        case .off: return ("Connect a controller.", "iPhone asks once to use Bluetooth. Choose Allow.")
        case .starting: return ("Turning on Bluetooth…", "If iPhone asks to use Bluetooth, choose Allow.")
        case .noBluetooth: return ("Bluetooth is off.", "Turn it on in Control Center or Settings.")
        case .denied: return ("Bluetooth is not allowed.", "Open Settings and turn on Bluetooth for this app.")
        case .connecting: return ("Connecting…", "Keep the controller near the iPhone.")
        case .searching where two && pads.count == 1: return ("Player 1 is ready.", "Player 2: hold the SYNC button on your controller, or on the other Joy-Con 2.")
        case .searching where two && pads.count > 1: return ("Both players are ready.", "Choose the two-player mode in the game.")
        case .searching: return pads.isEmpty ? ("Hold the SYNC button on the controller\nyou want to use.", "Let go when its player lights sweep from side to side.") : ("Ready to play.", "To add another controller, hold its SYNC button.")
        }
    }
    private func players(_ wide: Bool) -> some View {
        ScrollView {
            VStack(spacing: 22) {
                VStack(spacing: 6) {
                    Text(message.title).font(.title3.weight(.medium))
                    Text(message.detail).font(.subheadline).foregroundStyle(Look.soft)
                }.multilineTextAlignment(.center).padding(.top, 20).accessibilityElement(children: .combine)
                if status == .off && !unavailable { wideButton("Start Pairing", start) }
                if status == .denied { wideButton("Open Settings") { UIApplication.shared.open(URL(string: UIApplication.openSettingsURLString)!) } }
#if !GTA   // one player there
                HStack(spacing: 0) { tab("1 Player", two, false, choose); tab("2 Players", two, true, choose) }.frame(maxWidth: 420)
                if two { Text("Joy-Con 2: one per player, held sideways with the SL and SR buttons on top. The button on the right is A, the bottom one is B.").font(.footnote).foregroundStyle(Look.soft).multilineTextAlignment(.center).frame(maxWidth: 420) }
#endif
                let slots = max(two ? 2 : 1, pads.count)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: wide ? max(2, min(4, slots)) : min(2, slots)), spacing: 10) {
                    ForEach(0..<slots, id: \.self) { slot($0) }
                }.frame(maxWidth: slots == 1 ? 340 : .infinity)
                guide
            }.padding(.horizontal, 20).padding(.bottom, 24).frame(maxWidth: 900).frame(maxWidth: .infinity)
        }
    }
    private func wideButton(_ text: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Text(text).font(.body.weight(.semibold)).foregroundStyle(Look.light).frame(maxWidth: 340, minHeight: 50).background(Look.panel, in: .rect(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Look.light, lineWidth: 3).padding(-4)) }.buttonStyle(.plain)
    }
    @ViewBuilder private func slot(_ i: Int) -> some View {
        let next = i == pads.count && (status == .searching || status == .connecting)
        VStack(spacing: 8) {
            if pads.indices.contains(i) {
                Lights(player: pads[i].player)
                ControllerArt(pad: pads[i], marks: false)
                Text("P\(pads[i].player + 1)  \(pads[i].name)").font(.footnote.weight(.medium)).lineLimit(1).minimumScaleFactor(0.7)
            } else {
                Lights(player: nil)
                Image(systemName: next ? "dot.radiowaves.left.and.right" : "gamecontroller").font(.system(size: 30)).foregroundStyle(next ? Look.light : Color(white: 0.42)).opacity(next && pulse ? 0.35 : 1)
                    .frame(maxWidth: .infinity).aspectRatio(1.5, contentMode: .fit).accessibilityHidden(true)
                Text(next ? "Searching" : "Not connected").font(.footnote).foregroundStyle(Look.soft)
            }
        }
        .padding(12).background(Look.panel, in: .rect(cornerRadius: 8))
        .overlay { if pads.indices.contains(i) && pads[i].buttons != 0 { RoundedRectangle(cornerRadius: 10).strokeBorder(Look.light, lineWidth: 3).padding(-4) } }
        .contentShape(.rect).onTapGesture { if pads.indices.contains(i) { chosen = i; tested = [:]; testing = true } }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(pads.indices.contains(i) ? .isButton : [])
    }

    private var guide: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 0) { tab("Pro Controller 2", joycon, false) { joycon = $0 }; tab("Joy-Con 2", joycon, true) { joycon = $0 } }
            SyncDiagram(joycon: joycon)
            step(1, "Turn the Switch 2 off or move away from it, so the controller does not connect to it.")
            step(2, joycon ? "Take the Joy-Con 2 off the console. SYNC is between SL and SR, on the edge that attaches to it." : "SYNC is the small button on the top edge, next to the USB-C port.")
            step(3, "Hold SYNC until the player lights sweep from side to side, then let go.")
            step(4, joycon ? "Do the same on the other one. With 2 Players on, each player gets one Joy-Con 2, held sideways." : "It connects by itself in a few seconds.")
            Rectangle().fill(Color(white: 0.4)).frame(height: 1)
            Text("iPhone does not remember Switch 2 controllers: hold SYNC again each time you open a game. To use one on the Switch 2 again, attach the Joy-Con 2, or connect the Pro Controller 2 with a USB-C cable.")
                .font(.footnote).foregroundStyle(Look.soft).fixedSize(horizontal: false, vertical: true)
        }.frame(maxWidth: .infinity, alignment: .leading).padding(16).background(Look.panel, in: .rect(cornerRadius: 8))
    }
    private func tab(_ text: String, _ now: Bool, _ v: Bool, _ pick: @escaping (Bool) -> Void) -> some View {
        Button { pick(v) } label: {
            VStack(spacing: 6) { Text(text).font(.subheadline.weight(.semibold)).foregroundStyle(now == v ? Look.light : .white); Rectangle().fill(now == v ? Look.light : Color(white: 0.4)).frame(height: now == v ? 3 : 1).frame(height: 3) }
                .frame(maxWidth: .infinity, minHeight: 44).contentShape(.rect)
        }.buttonStyle(.plain).accessibilityAddTraits(now == v ? .isSelected : [])
    }
    private func step(_ n: Int, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) { Text("\(n)").font(.headline).foregroundStyle(Look.light).frame(width: 16); Text(text).font(.subheadline).fixedSize(horizontal: false, vertical: true) }.accessibilityElement(children: .combine)
    }

    // MARK: Button tester

    private func tester(_ pad: Pad, _ wide: Bool) -> some View {
        let list = keys(pad.kind), seen = tested[pad.id] ?? 0, count = list.filter { seen & $0.bit != 0 }.count
        let info = VStack(spacing: 12) {
            Text(list.filter { pad.buttons & $0.bit != 0 }.map(\.name).joined(separator: " + ").nonEmpty ?? "Press any button").font(.title3.weight(.semibold)).foregroundStyle(pad.buttons != 0 ? Look.light : .white).lineLimit(2).minimumScaleFactor(0.6).frame(height: 52)
            Text(count == list.count ? "All \(list.count) buttons work" : "\(count) of \(list.count) buttons pressed").font(.subheadline).foregroundStyle(count == list.count ? Look.led : Look.soft)
            HStack(spacing: 24) { if pad.kind != 3 { stick("Left stick", pad.axis[0], pad.axis[1]) }; if pad.kind != 2 { stick("Right stick", pad.axis[2], pad.axis[3]) } }
            if pads.count > 1 { HStack(spacing: 10) { ForEach(pads) { p in
                Button { chosen = p.id } label: { Lights(player: p.player).padding(.horizontal, 12).frame(minHeight: 44).background(Look.panel, in: .rect(cornerRadius: 6)).overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(p.id == chosen ? Look.light : .clear, lineWidth: 2)) }
                    .buttonStyle(.plain).accessibilityLabel("Player \(p.player + 1), \(p.name)")
            } } }
        }
        let layout = wide ? AnyLayout(HStackLayout(spacing: 20)) : AnyLayout(VStackLayout(spacing: 20))
        return layout { ControllerArt(pad: pad, tested: seen).frame(maxWidth: 620); info.frame(maxWidth: wide ? 260 : .infinity) }.padding(16)
    }
    private func stick(_ name: String, _ x: CGFloat, _ y: CGFloat) -> some View {
        VStack(spacing: 6) {
            ZStack {
                Circle().fill(Color(white: 0.1)); Circle().strokeBorder(Color(white: 0.5), lineWidth: 1)
                Rectangle().fill(Color(white: 0.3)).frame(height: 1); Rectangle().fill(Color(white: 0.3)).frame(width: 1)
                Circle().fill(Look.light).frame(width: 12, height: 12).offset(x: x * 32, y: -y * 32)
            }.frame(width: 76, height: 76).accessibilityHidden(true)
            Text(name).font(.caption).foregroundStyle(Look.soft)
            Text("\(Int((x * 100).rounded())), \(Int((y * 100).rounded()))").font(.caption.monospacedDigit())
        }.accessibilityElement(children: .combine)
    }
}
private extension String { var nonEmpty: String? { isEmpty ? nil : self } }

// The edge of the controller that has Sync, with Sync lit
private struct SyncDiagram: View {
    let joycon: Bool

    var body: some View {
        HStack(spacing: joycon ? 26 : 18) {
            if joycon { key("SL") } else { key("L"); Spacer(minLength: 0); usb }
            sync
            if joycon { key("SR") } else { Spacer(minLength: 0); key("R") }
        }
        .padding(.horizontal, 22).frame(height: 64).frame(maxWidth: joycon ? 300 : .infinity)
        .background(LinearGradient(colors: [Color(white: 0.28), Color(white: 0.17)], startPoint: .top, endPoint: .bottom), in: .rect(cornerRadius: joycon ? 14 : 32))
        .overlay(RoundedRectangle(cornerRadius: joycon ? 14 : 32).strokeBorder(.white.opacity(0.12)))
        .padding(.bottom, 30)   // room for the label under Sync
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(joycon ? "Sync is between SL and SR on the edge that attaches to the console" : "Sync is on the top edge, next to the USB-C port")
    }

    private func key(_ name: String) -> some View {
        Text(name).font(.caption.weight(.bold)).foregroundStyle(.secondary).frame(width: 54, height: 24).background(Color(white: 0.1), in: .capsule)
    }
    private var usb: some View {
        Capsule().fill(.black).frame(width: 38, height: 14).overlay(Capsule().strokeBorder(Color(white: 0.5), lineWidth: 1.5))
            .overlay { Text("USB-C").font(.caption2).foregroundStyle(.secondary).fixedSize().offset(y: 46) }
    }
    private var sync: some View {
        Circle().fill(Look.light).frame(width: 16, height: 16)
            .background { Circle().fill(Look.light.opacity(0.3)).frame(width: 34, height: 34) }
            .overlay { Text("SYNC").font(.caption.weight(.bold)).foregroundStyle(Look.light).fixedSize().offset(y: 46) }
    }
}


@_cdecl("dm_pairing_screen")
public func presentPairingScreen() { presentOverGame { PairingScreen(done: $0) } }
@_cdecl("dm_pairing_test_page")
public func openPairingTester(_ pad: Int32) { NotificationCenter.default.post(name: PairingScreen.openTester, object: nil) }   // the simulator test takes its picture
