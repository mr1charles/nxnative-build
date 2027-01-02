// What PairingScreen.swift uses from the app, for the add-on build (the app's own copies are in ControlsScreen.swift and LauncherSettings.swift)
import SwiftUI
import UIKit

enum ControlsScreen {   // DM_BTN_* bit numbers
    static let buttons: [(bit: Int32, name: String)] = [
        (0, "A"), (1, "B"), (2, "X"), (3, "Y"), (6, "L"), (7, "R"), (8, "ZL"), (9, "ZR"), (10, "Plus"), (11, "Minus"), (4, "Left stick press"), (5, "Right stick press"),
        (13, "D-pad up"), (15, "D-pad down"), (12, "D-pad left"), (14, "D-pad right"),
    ]
}

struct SavedSetting { let env: String }
struct SavedSettings {   // the "Switch 2 controllers" choice as the game's settings screen saves it
    let settings = [SavedSetting(env: "DM_SW2")]
    var values: [String: String] { ["DM_SW2": UserDefaults.standard.string(forKey: "launcher.DM_SW2") ?? "0"] }
    func choose(_ s: SavedSetting, _ v: String) { UserDefaults.standard.set(v, forKey: "launcher." + s.env) }
}
let gameMenuModel: SavedSettings? = SavedSettings()

func presentOverGame<V: View>(_ content: (@escaping () -> Void) -> V) {
    let windows = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }
    guard var top = windows.first?.rootViewController else { return }
    while let next = top.presentedViewController, !next.isBeingDismissed { top = next }
    weak var shown: UIViewController?
    let screen = UIHostingController(rootView: content { shown?.dismiss(animated: true) })
    screen.overrideUserInterfaceStyle = .dark
    shown = screen
    top.present(screen, animated: true)
}
