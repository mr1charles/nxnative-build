# mkpatch.py REPO : the smaller, movable touch layout for GTA 0.6.2 (edits touch_controls.cpp and menu.cpp; stops if the source is not what it expects)
import sys,pathlib
R=pathlib.Path(sys.argv[1])/'gtav/src/native'
def edit(name,subs):
    p=R/name; s=p.read_text()
    for a,b in subs:
        assert s.count(a)==1,(name,s.count(a),a[:70]); s=s.replace(a,b)
    p.write_text(s)
T=(R/'touch_controls.cpp').read_text()
a=T.index('const Control kControls[] = {'); b=T.index('constexpr int kControlCount')
TABLE='''const Control kControls[] = {
    {"A", kButton, X_INPUT_GAMEPAD_A, false, -0.34f, 0.89f, 0.062f},
    {"B", kButton, X_INPUT_GAMEPAD_B, false, -0.21f, 0.77f, 0.062f},
    {"X", kButton, X_INPUT_GAMEPAD_X, false, -0.47f, 0.77f, 0.062f},
    {"Y", kButton, X_INPUT_GAMEPAD_Y, false, -0.34f, 0.65f, 0.062f},
    {"RB", kButton, X_INPUT_GAMEPAD_RIGHT_SHOULDER, false, -0.12f, 0.10f, 0.052f},
    {"RT", kTrigger, 0, true, -0.12f, 0.25f, 0.065f},
    {"R3", kButton, X_INPUT_GAMEPAD_RIGHT_THUMB, false, -0.56f, 0.91f, 0.038f},
    {"LB", kButton, X_INPUT_GAMEPAD_LEFT_SHOULDER, false, 0.12f, 0.10f, 0.052f},
    {"LT", kTrigger, 0, false, 0.12f, 0.25f, 0.065f},
    {"L3", kButton, X_INPUT_GAMEPAD_LEFT_THUMB, false, 0.56f, 0.91f, 0.038f},
    {"+", kDpad, 0, false, 0.31f, 0.13f, 0.085f},   // one round D-pad: the side touched is the direction
    {"Back", kButton, X_INPUT_GAMEPAD_BACK, false, 0.0f, 0.05f, 0.036f},   // x set at runtime (centre)
    {"Start", kButton, X_INPUT_GAMEPAD_START, false, 0.0f, 0.05f, 0.036f},
    {"Menu", kMenu, 0, false, 0.0f, 0.05f, 0.036f},  // the settings menu (centre top)
};
'''
(R/'touch_controls.cpp').write_text(T[:a]+TABLE+T[b:])
edit('touch_controls.cpp',[
('#include <mutex>\n','#include <cstdio>\n#include <mutex>\n#include <string>\n'),
('#define GTAV_TOUCH_SCALE_DEFAULT 1.3\n#define GTAV_TOUCH_INSET_DEFAULT 0.16','#define GTAV_TOUCH_SCALE_DEFAULT 1.0\n#define GTAV_TOUCH_INSET_DEFAULT 0.0'),
('''(screen heights)");
''','''(screen heights)");
REXCVAR_DEFINE_DOUBLE(gtav_touch_opacity, 0.6, "GTAV", "On-screen gamepad: how visible the controls are (0.1 to 1)");
// "A=-120,35;LT=0,-80": how far each control was moved, in 1/1000 of the screen height.
REXCVAR_DEFINE_STRING(gtav_touch_layout, "", "GTAV", "On-screen gamepad: controls moved by the player");
'''),
('enum Kind { kButton, kTrigger, kMenu };','enum Kind { kButton, kTrigger, kMenu, kDpad };'),
('''float CenterX(int i, float w, float h) {
''','''float Opacity() { return float(std::clamp(REXCVAR_GET(gtav_touch_opacity), 0.1, 1.0)); }

// Moving controls (menu: "Move buttons"). Offsets are in screen heights, guarded by g_move_mutex.
struct Offset { float x = 0, y = 0; };
Offset g_offsets[kControlCount];
std::mutex g_move_mutex;
std::atomic<bool> g_editing{false};
bool g_layout_loaded = false;

Offset GetOffset(int i) {
  std::lock_guard lock(g_move_mutex);
  if (!g_layout_loaded) {
    g_layout_loaded = true;
    const std::string all = REXCVAR_GET(gtav_touch_layout);
    for (size_t at = 0; at < all.size();) {
      size_t end = all.find(';', at);
      if (end == std::string::npos) end = all.size();
      const std::string item = all.substr(at, end - at);
      const size_t eq = item.find('=');
      int x = 0, y = 0;
      if (eq != std::string::npos && std::sscanf(item.c_str() + eq + 1, "%d,%d", &x, &y) == 2)
        for (int c = 0; c < kControlCount; c++)
          if (item.compare(0, eq, kControls[c].label) == 0)
            g_offsets[c] = {std::clamp(x, -4000, 4000) / 1000.0f, std::clamp(y, -1000, 1000) / 1000.0f};
      at = end + 1;
    }
  }
  return g_offsets[i];
}

void StoreLayout() {
  std::string all;
  {
    std::lock_guard lock(g_move_mutex);
    for (int c = 0; c < kControlCount; c++) {
      const int x = int(std::lround(g_offsets[c].x * 1000)), y = int(std::lround(g_offsets[c].y * 1000));
      if (x || y) all += std::string(all.empty() ? "" : ";") + kControls[c].label + "=" + std::to_string(x) + "," + std::to_string(y);
    }
  }
  rex::cvar::SetFlagByName("gtav_touch_layout", all);
}

float BaseX(int i, float w, float h) {
'''),
('float CenterY(int i, float h) {','float BaseY(int i, float h) {'),
('''float Radius(int i, float h) {''','''// Always fully on the screen, wherever the player put it. Menu can't be moved: it ends the moving.
float CenterX(int i, float w, float h) {
  const float r = kControls[i].r * Scale() * h;
  return std::clamp(BaseX(i, w, h) + GetOffset(i).x * h, r, std::max(r, w - r));
}
float CenterY(int i, float h) {
  const float r = kControls[i].r * Scale() * h;
  return std::clamp(BaseY(i, h) + GetOffset(i).y * h, r, std::max(r, h - r));
}

float Radius(int i, float h) {'''),
('''    if (f.owner >= 0 && kControls[f.owner].kind == kMenu) {
''','''    if (f.owner >= 0 && kControls[f.owner].kind == kMenu) {
      if (g_editing.exchange(false)) {  // done moving: back to the menu, which saves
        StoreLayout();
        g_fingers.clear();
      }
'''),
('''    if (menu::IsOpen()) return true;
''','''    if (menu::IsOpen()) return true;
    if (g_editing && f.owner == kNone) return true;
'''),
('''    if (it != g_fingers.end()) {
''','''    if (it != g_fingers.end()) {
      if (g_editing && it->second.owner >= 0) {
        const int i = it->second.owner;
        const float r = Radius(i, h);
        const float cx = std::clamp(CenterX(i, w, h) + x - it->second.x, r, std::max(r, w - r));
        const float cy = std::clamp(CenterY(i, h) + y - it->second.y, r, std::max(r, h - r));
        std::lock_guard move(g_move_mutex);
        g_offsets[i] = {(cx - BaseX(i, w, h)) / h, (cy - BaseY(i, h)) / h};
      }
'''),
('''int16_t Axis(float v) {''','''// The round D-pad: eight directions, nothing in the very middle.
uint16_t DpadButtons(int i, const Finger& f, float w, float h) {
  const float dx = f.x - CenterX(i, w, h), dy = f.y - CenterY(i, h), len = std::sqrt(dx * dx + dy * dy);
  if (len < Radius(i, h) * 0.2f) return 0;
  uint16_t b = 0;
  if (dx > len * 0.5f) b |= X_INPUT_GAMEPAD_DPAD_RIGHT;
  if (dx < -len * 0.5f) b |= X_INPUT_GAMEPAD_DPAD_LEFT;
  if (dy > len * 0.5f) b |= X_INPUT_GAMEPAD_DPAD_DOWN;
  if (dy < -len * 0.5f) b |= X_INPUT_GAMEPAD_DPAD_UP;
  // The game gives every direction its own job (phone, radio, ...): only the stronger one counts.
  if (b & (b - 1))
    b &= std::fabs(dx) > std::fabs(dy) ? (X_INPUT_GAMEPAD_DPAD_LEFT | X_INPUT_GAMEPAD_DPAD_RIGHT)
                                       : (X_INPUT_GAMEPAD_DPAD_UP | X_INPUT_GAMEPAD_DPAD_DOWN);
  return b;
}

int16_t Axis(float v) {'''),
('  for (auto& [id, f] : g_fingers) {\n    if (f.owner >= 0) {\n      const Control& c','  for (auto& [id, f] : g_fingers) {\n    if (g_editing) break;  // fingers move the controls, not the player\n    if (f.owner >= 0) {\n      const Control& c'),
('''        (c.right ? rt : lt) = 0xFF;
''','''        (c.right ? rt : lt) = 0xFF;
      else if (c.kind == kDpad)
        buttons |= DpadButtons(f.owner, f, g_w.load(), h);
'''),
('''  const ImU32 fill = IM_COL32(255, 255, 255, 40), fill_on = IM_COL32(255, 255, 255, 110);
  const ImU32 edge = IM_COL32(255, 255, 255, 120), text = IM_COL32(255, 255, 255, 200);
''','''  const bool editing = g_editing;
  const float o = editing ? 1.0f : Opacity();
  const auto white = [o](int a) { return IM_COL32(255, 255, 255, int(a * o)); };
  const ImU32 fill = white(40), fill_on = white(150), edge = white(120), text = white(220);
'''),
('''    const char* label = kControls[i].label;
    float size = r * 0.8f;
''','''    if (kControls[i].kind == kDpad) {  // four arrows
      const float in = r * 0.45f, out = r * 0.8f, half = r * 0.2f;
      list->AddTriangleFilled(ImVec2(c.x, c.y - out), ImVec2(c.x - half, c.y - in), ImVec2(c.x + half, c.y - in), text);
      list->AddTriangleFilled(ImVec2(c.x, c.y + out), ImVec2(c.x + half, c.y + in), ImVec2(c.x - half, c.y + in), text);
      list->AddTriangleFilled(ImVec2(c.x - out, c.y), ImVec2(c.x - in, c.y + half), ImVec2(c.x - in, c.y - half), text);
      list->AddTriangleFilled(ImVec2(c.x + out, c.y), ImVec2(c.x + in, c.y - half), ImVec2(c.x + in, c.y + half), text);
      continue;
    }
    const char* label = editing && kControls[i].kind == kMenu ? "Done" : kControls[i].label;
    float size = r * 0.8f;
'''),
('''  for (auto& s : sticks) {
    if (!s.on) continue;
''','''  for (auto& s : sticks) {
    if (!s.on || editing) continue;
'''),
('''bool Visible() {
''','''void StartEditing() {
  std::lock_guard lock(g_mutex);
  g_fingers.clear();
  g_editing = true;
}

void ResetLayout() {
  {
    std::lock_guard lock(g_move_mutex);
    for (Offset& c : g_offsets) c = {};
    g_layout_loaded = true;
  }
  StoreLayout();
}

bool Visible() {
'''),
])
H=(R/'touch_controls.h'); h=H.read_text(); k='bool Visible();'; assert h.count(k)==1; H.write_text(h.replace(k,k+'\n// "Move buttons": drag the controls; the Menu button ("Done") ends it.\nvoid StartEditing();\nvoid ResetLayout();'))
edit('menu.cpp',[
('    "gtav_touch_scale",\n','    "gtav_touch_scale",\n    "gtav_touch_opacity",\n    "gtav_touch_layout",\n'),
('''&size, 0.7f, 1.4f, "%.2f")) {
      rex::cvar::SetFlagByName("gtav_touch_scale", std::to_string(size));
      changed = true;
    }
''','''&size, 0.7f, 1.4f, "%.2f")) {
      rex::cvar::SetFlagByName("gtav_touch_scale", std::to_string(size));
      changed = true;
    }
    float seen = float(std::atof(rex::cvar::GetFlagByName("gtav_touch_opacity").c_str()));
    if (ImGui::SliderFloat(wide("Touch button visibility", 200.0f), &seen, 0.1f, 1.0f, "%.2f")) {
      rex::cvar::SetFlagByName("gtav_touch_opacity", std::to_string(seen));
      changed = true;
    }
    if (ImGui::Button("Move buttons")) {
      touch::StartEditing();
      g_open = false;
    }
    ImGui::SameLine();
    if (ImGui::Button("Reset buttons")) {
      touch::ResetLayout();
      changed = true;
    }
'''),
('  bool was_open = g_open.exchange(!g_open.load());\n','  bool was_open = g_open.exchange(!g_open.load());\n  if (!was_open && !std::getenv("GTAV_IGNORE_SETTINGS")) SaveSettings();  // buttons moved on the screen\n'),
])

# --- Cheats: a small button that opens a panel of big buttons; the bundled Lua mod scripts/cheats does the work ---
here=pathlib.Path(__file__).resolve().parent/'cheats'
edit('touch_controls.cpp',[
('kMenu, kDpad };','kMenu, kDpad, kCheats };'),
('''    {"Menu", kMenu, 0, false, 0.0f, 0.05f, 0.036f},  // the settings menu (centre top)
''','''    {"Menu", kMenu, 0, false, 0.0f, 0.05f, 0.036f},  // the settings menu (centre top)
    {"Cheat", kCheats, 0, false, 0.0f, 0.05f, 0.036f},  // the cheats panel (right of Start)
'''),
('''  if (c.button == X_INPUT_GAMEPAD_BACK) return''','''  if (c.kind == kCheats) return w * 0.5f + 0.30f * s * h;
  if (c.button == X_INPUT_GAMEPAD_BACK) return'''),
('''    if (g_editing && f.owner == kNone) return true;
''','''    if (g_editing && f.owner == kNone) return true;
    if (!g_editing && f.owner >= 0 && kControls[f.owner].kind == kCheats) {
      menu::OpenCheats();  // not a game input either
      return true;
    }
'''),
])
h=R/'menu.h'; s=h.read_text(); assert s.count('void OnEscape();\n')==1
h.write_text(s.replace('void OnEscape();\n','void OnEscape();\nvoid OpenCheats();  // the cheats panel (touch_controls.cpp)\n'))
lua=(here/'main.lua').read_text(); ini=(here/'mod.ini').read_text(); assert ')MOD"' not in lua+ini
edit('menu.cpp',[
('void Build(uint32_t fps, double frame_ms) {\n  bool open = true;\n','''std::atomic<bool> g_cheats{false};  // the open menu is the cheats panel

// The mod that carries the cheats out, written to scripts/cheats when it is missing or older.
constexpr const char* kCheatsIni = R"MOD('''+ini+''')MOD";
constexpr const char* kCheatsLua = R"MOD('''+lua+''')MOD";
void InstallCheats() {
  const auto dir = ExeDir() / "scripts" / "cheats";
  std::error_code ec;
  std::filesystem::create_directories(dir, ec);
  for (const auto& [name, want] : {std::pair{"mod.ini", kCheatsIni}, std::pair{"main.lua", kCheatsLua}}) {
    std::ifstream in(dir / name, std::ios::binary);
    const std::string have((std::istreambuf_iterator<char>(in)), std::istreambuf_iterator<char>());
    if (have == want) continue;
    in.close();
    std::ofstream out(dir / name, std::ios::binary | std::ios::trunc);
    if (!(out << want)) REXLOG_WARN("[native] could not write scripts/cheats/{}", name);
  }
}

// The names are ours (no quotes in them): they go into a line of Lua as they are.
void Cheat(const std::string& what) {
  script::Ask(script::Request::kEval, "local m = require('menu') m.cheats = m.cheats or {} m.cheats[#m.cheats + 1] = '" + what + "'");
}

void BuildCheats() {
  const ImVec2 display = ImGui::GetIO().DisplaySize;
  const float top = touch::MenuButtonBottom(display.y) + display.y * 0.015f;
  ImGui::SetNextWindowPos(ImVec2(display.x * 0.5f, top), ImGuiCond_Always, ImVec2(0.5f, 0.0f));
  ImGui::SetNextWindowSizeConstraints(ImVec2(0.0f, 0.0f), ImVec2(display.x, display.y - top - 4.0f * g_scale));
  ImGui::SetNextWindowSize(ImVec2(std::min(display.x * 0.94f, 800.0f * g_scale), 0.0f), ImGuiCond_Always);
  ImGui::Begin("Cheats", nullptr, ImGuiWindowFlags_NoTitleBar | ImGuiWindowFlags_NoMove | ImGuiWindowFlags_NoResize |
                                      ImGuiWindowFlags_NoCollapse | ImGuiWindowFlags_NoSavedSettings);
  const float gap = ImGui::GetStyle().ItemSpacing.x;
  const float width = (ImGui::GetContentRegionAvail().x - 3.0f * gap) / 4.0f;
  const ImVec2 size(width, display.y * 0.085f);
  std::string state = "Load a save first: cheats start a few seconds after the game does.";
  for (const auto& m : script::Snapshot().mods)
    if (m.id == "cheats") state = m.status == "running" || m.status == "waiting" ? "" : "Cheats " + m.status + " " + m.error;
  ImGui::AlignTextToFramePadding();
  ImGui::TextUnformatted(state.empty() ? "Cheats (save your game first)" : state.c_str());
  ImGui::SameLine(ImGui::GetWindowContentRegionMax().x - width);
  if (ImGui::Button("Close", size)) g_open = false;
  if (!state.empty()) ImGui::BeginDisabled();

  ImGui::TextDisabled("On / off (green is on; all off again when the game restarts)");
  struct Toggle { const char *label, *name; bool on; };
  static Toggle toggles[] = {{"Invincible", "god", false},          {"Infinite ammo", "ammo", false},
                             {"Never wanted", "never_wanted", false}, {"Unbreakable car", "car_god", false},
                             {"Fast run", "fast_run", false},        {"Super jump", "super_jump", false},
                             {"Explosive bullets", "boom", false},   {"Slow motion", "slow_mo", false}};
  int n = 0;
  for (auto& t : toggles) {
    if (n++ % 4) ImGui::SameLine();
    const bool lit = t.on;
    if (lit) ImGui::PushStyleColor(ImGuiCol_Button, ImVec4(0.10f, 0.55f, 0.20f, 1.0f));
    if (ImGui::Button(t.label, size)) {
      t.on = !t.on;
      Cheat(std::string(t.name) + (t.on ? " on" : " off"));
    }
    if (lit) ImGui::PopStyleColor();
  }
  auto row = [&](const char* title, std::initializer_list<std::pair<const char*, const char*>> items) {
    ImGui::TextDisabled("%s", title);
    int i = 0;
    for (const auto& [label, name] : items) {
      if (i++ % 4) ImGui::SameLine();
      if (ImGui::Button(label, size)) Cheat(name);
    }
  };
  row("Do it now", {{"Health + armour", "heal"}, {"All weapons", "weapons"}, {"+$1,000,000", "money"},
                    {"Fix my car", "fix_car"}, {"Wanted +1", "wanted_up"}, {"Lose the police", "wanted_clear"},
                    {"Go to map marker", "marker"}, {"Change weather", "weather"}, {"6 hours later", "time"}});
  row("Get in a", {{"Supercar", "spawn ADDER"}, {"Motorbike", "spawn BATI"}, {"Tank", "spawn RHINO"},
                   {"Attack helicopter", "spawn BUZZARD"}, {"Fighter jet", "spawn LAZER"}, {"Monster truck", "spawn MONSTER"},
                   {"BMX", "spawn BMX"}, {"Boat", "spawn JETMAX"}});
  if (!state.empty()) ImGui::EndDisabled();
  ImGui::End();
}

void Build(uint32_t fps, double frame_ms) {
  if (g_cheats) return BuildCheats();
  bool open = true;
'''),
('void OnEscape() {\n','''void OpenCheats() {
  {
    std::lock_guard lock(g_input_mutex);
    g_input.clear();
  }
  g_cheats = true;
  g_open = true;
}
void OnEscape() {
  if (!g_open) g_cheats = false;
'''),
('void LoadSettings() {\n','void LoadSettings() {\n  InstallCheats();\n'),
])
