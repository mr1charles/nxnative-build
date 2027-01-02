// The Switch 2 controller pairing screen: where Sync is, what to do, and what Bluetooth is doing now (DmGamepad.m dm_sw2_*). Opened from the settings
// screen, where a controller stays connected until the game takes it, and from the in-game menu.
import SwiftUI
import UIKit

private enum PairStatus: Int32 { case off, starting, noBluetooth, denied, searching, connecting }   // pad_switch2_apple.h DM_SWITCH2_*

private struct PairedPad: Identifiable, Equatable { let id: Int; let name: String }

struct PairingScreen: View {
    let done: () -> Void
    @State private var joycon = false
    @State private var status = PairStatus.off
    @State private var pads: [PairedPad] = []
    @State private var pressed: [Int: (button: String, at: Date)] = [:]   // kept a second, so a short press can be read
    @State private var unavailable = false

    private func start() {
        if let m = gameMenuModel, let s = m.settings.first(where: { $0.env == "DM_SW2" }) { m.choose(s, "1") }   // on for the next starts too
        unavailable = !dm_sw2_pair()
        poll()
    }

    private func poll() {
        let now = PairStatus(rawValue: dm_sw2_status()) ?? .off
        if now != status { status = now }
        var list: [PairedPad] = []
        while let name = dm_sw2_pad_name(Int32(list.count)) { list.append(PairedPad(id: list.count, name: String(cString: name))) }
        if list != pads { pads = list; pressed = [:] }
        for pad in list {
            let bit = dm_sw2_pad_pressed(Int32(pad.id))
            if let button = ControlsScreen.buttons.first(where: { $0.bit == bit }) { pressed[pad.id] = (button.name, .now) }
            else if let last = pressed[pad.id], last.at.timeIntervalSinceNow < -1 { pressed[pad.id] = nil }
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    statusCard
                    ForEach(pads) { padCard($0) }
                    guide
                    tips
                }
                .frame(maxWidth: 560).padding(16).frame(maxWidth: .infinity)
            }
            .background(Color(white: 0.07).ignoresSafeArea())
            .navigationTitle("Switch 2 controllers")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done", action: done) } }
        }
        .preferredColorScheme(.dark)
        .task {
            if gameMenuModel?.values["DM_SW2"] == "1" { start() }   // already turned on: no need to ask again
            while !Task.isCancelled { poll(); try? await Task.sleep(for: .milliseconds(50)) }
        }
    }

    // MARK: Status

    private var statusText: (icon: String, tint: Color, title: String, detail: String) {
        if unavailable { return ("exclamationmark.triangle.fill", .orange, "Bluetooth is not available", "This copy of the game was installed without Bluetooth support.") }
        switch status {
        case .off: return ("gamecontroller.fill", .blue, "Connect a controller", "iPhone asks once to use Bluetooth. Choose Allow.")
        case .starting: return ("dot.radiowaves.left.and.right", .blue, "Turning on Bluetooth", "If iPhone asks to use Bluetooth, choose Allow.")
        case .noBluetooth: return ("exclamationmark.triangle.fill", .orange, "Bluetooth is off", "Turn on Bluetooth in Control Center or Settings.")
        case .denied: return ("lock.fill", .orange, "Bluetooth is not allowed", "Open Settings and turn on Bluetooth for this app.")
        case .searching:
            return pads.isEmpty ? ("dot.radiowaves.left.and.right", .blue, "Looking for a controller", "Hold the Sync button until the player lights sweep.")
                : ("checkmark.circle.fill", .green, pads.count == 1 ? "Controller connected" : "\(pads.count) controllers connected", "Ready to play. To add another, hold its Sync button.")
        case .connecting: return ("dot.radiowaves.left.and.right", .blue, "Connecting", "Controller found. Keep it near the iPhone.")
        }
    }

    private var statusCard: some View {
        let t = statusText
        return VStack(spacing: 14) {
            HStack(spacing: 14) {
                Image(systemName: t.icon).font(.system(size: 22, weight: .semibold)).foregroundStyle(t.tint)
                    .symbolEffect(.variableColor.iterative, isActive: t.icon == "dot.radiowaves.left.and.right")
                    .frame(width: 48, height: 48).background(t.tint.opacity(0.16), in: .circle).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(t.title).font(.headline)
                    Text(t.detail).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .accessibilityElement(children: .combine)
            if status == .off && !unavailable {
                Button(action: start) { Text("Start pairing").frame(maxWidth: .infinity) }.buttonStyle(.borderedProminent).controlSize(.large)
            } else if status == .denied {
                Button { UIApplication.shared.open(URL(string: UIApplication.openSettingsURLString)!) } label: { Text("Open Settings").frame(maxWidth: .infinity) }
                    .buttonStyle(.borderedProminent).controlSize(.large)
            }
        }
        .card()
    }

    private func padCard(_ pad: PairedPad) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "gamecontroller.fill").foregroundStyle(.green).accessibilityHidden(true)
            Text(pad.name).font(.body.weight(.medium))
            Spacer(minLength: 8)
            if let button = pressed[pad.id]?.button {
                Text(button).font(.subheadline.weight(.semibold)).padding(.horizontal, 12).padding(.vertical, 5).background(.green.opacity(0.25), in: .capsule)
            } else {
                Text("Press a button to test").font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .frame(minHeight: 30)
        .card()
    }

    // MARK: Guide

    private var guide: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("How to pair").font(.title3.weight(.semibold))
            Picker("Controller", selection: $joycon) {
                Text("Pro Controller 2").tag(false)
                Text("Joy-Con 2").tag(true)
            }
            .pickerStyle(.segmented)
            SyncDiagram(joycon: joycon)
            step(1, "Keep the Switch 2 out of the way", "Turn the console off or move away from it, so the controller does not connect to the console.")
            step(2, "Find the Sync button", joycon ? "Take the Joy-Con 2 off the console. Sync is the small button between SL and SR, on the edge that attaches to it."
                                                   : "Sync is the small button on the top edge, next to the USB-C port.")
            step(3, "Hold Sync", "Keep it pressed until the player lights sweep from side to side, then let go.")
            step(4, joycon ? "Do the same on the other one" : "Wait for the lights to stop",
                 joycon ? "Left and right join as one player. For one player each, hold SL and SR together on one Joy-Con 2." : "It connects by itself in a few seconds. Press a button to test it above.")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private func step(_ n: Int, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(n)").font(.subheadline.weight(.bold)).frame(width: 28, height: 28).background(.blue, in: .circle)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.body.weight(.semibold))
                Text(detail).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var tips: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Good to know").font(.title3.weight(.semibold))
            tip("arrow.clockwise", "iPhone does not remember Switch 2 controllers. Hold Sync again each time you open a game.")
            tip("gamecontroller", "To use it on the Switch 2 again, attach the Joy-Con 2, or connect the Pro Controller 2 with a USB-C cable.")
            tip("gearshape", "Any other controller, such as Xbox, PlayStation or the first Switch Pro Controller, pairs in iPhone Settings > Bluetooth.")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private func tip(_ icon: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon).foregroundStyle(.blue).frame(width: 28).accessibilityHidden(true)
            Text(text).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }
}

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
        Circle().fill(.blue).frame(width: 16, height: 16)
            .background { Circle().fill(.blue.opacity(0.3)).frame(width: 34, height: 34) }
            .overlay { Text("Sync").font(.caption.weight(.bold)).foregroundStyle(.blue).fixedSize().offset(y: 46) }
    }
}

private extension View {
    func card() -> some View { padding(16).background(Color(white: 0.13), in: .rect(cornerRadius: 18)) }
}

@_cdecl("dm_pairing_screen")
public func presentPairingScreen() { presentOverGame { PairingScreen(done: $0) } }
