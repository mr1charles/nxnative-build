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

# All shaders first: the app carries a list of the pipelines the game uses (pipelines_seed.bin, added when the
# ipa is packed); they are compiled before the first game frame, behind a progress screen.
edit('backend.cpp',[
('#define GTAV_HOLD_MAX_MS_DEFAULT 5000\n#define GTAV_WARM_GATE_DEFAULT 300\n',
 '#define GTAV_HOLD_MAX_MS_DEFAULT 500\n#define GTAV_WARM_GATE_DEFAULT 1800\n'),
('    file_ = std::fopen(file.string().c_str(), "ab");\n','''    file_ = std::fopen(file.string().c_str(), "ab");
    first += AddSeeds(all);
'''),
(''' private:
  enum State { kQueued, kCompiling, kDone, kTaken };
''','''  // The start waits for the gate (the game does not run meanwhile). Asked about 30 times a second;
  // gives up when nothing got done for 2,000 asks in a row (counted, not timed: iOS may suspend the app).
  bool HoldStart() {
    const uint32_t left = GateLeft();
    if (left != hold_left_) hold_left_ = left, hold_idle_ = 0;
    return left && ++hold_idle_ < 2000;
  }

 private:
  enum State { kQueued, kCompiling, kDone, kTaken };
  // The key of a record of pipelines_seed.bin: its description (the renderer's keys are made from
  // the game's registers, which a list from another device does not have).
  static uint64_t SeedKey(uint64_t vs, uint64_t ps, const std::vector<uint8_t>& bytes) {
    const uint64_t shaders[2] = {vs, ps};
    return Hash(bytes.data(), bytes.size(), Hash(shaders, sizeof(shaders)));
  }
  // Adds the pipelines of <app>/pipelines_seed.bin that no record in `all` describes yet.
  template <class Records> uint32_t AddSeeds(Records& all) {
    FILE* f = std::fopen((std::filesystem::path(spirv_dir_).parent_path() / "pipelines_seed.bin").string().c_str(), "rb");
    if (!f) return 0;
    std::set<uint64_t> have;
    for (auto& rec : all) have.insert(SeedKey(rec->vs, rec->ps, rec->bytes));
    uint32_t head[2], added = 0;
    uint64_t ids[3];  // number, vertex shader, pixel shader
    while (std::fread(head, 4, 2, f) == 2 && head[0] == kMagic && head[1] >= 24 && head[1] < 65536 &&
           std::fread(ids, 8, 3, f) == 3) {
      auto rec = std::make_shared<Record>();
      rec->vs = ids[1], rec->ps = ids[2];
      rec->bytes.resize(head[1] - 24);
      if (std::fread(rec->bytes.data(), 1, rec->bytes.size(), f) != rec->bytes.size()) break;
      rec->key = SeedKey(rec->vs, rec->ps, rec->bytes);
      if (!have.insert(rec->key).second) continue;
      rec->priority = true;
      records_[rec->key] = rec;
      all.push_back(rec);
      added++;
    }
    std::fclose(f);
    REXLOG_INFO("[native] pipeline warm-up: {} pipelines added from the app's own list", added);
    return added;
  }
  uint32_t hold_left_ = 0, hold_idle_ = 0;
'''),
('  std::unique_ptr<RenderPipeline> Take(uint64_t key, const std::vector<uint8_t>& bytes, double budget_ms,\n',
 '  std::unique_ptr<RenderPipeline> Take(uint64_t key, uint64_t vs, uint64_t ps, const std::vector<uint8_t>& bytes, double budget_ms,\n'),
('''    auto it = records_.find(key);
    if (it == records_.end()) return nullptr;
''','''    auto it = records_.find(key);
    if (it == records_.end()) it = records_.find(SeedKey(vs, ps, bytes));
    if (it == records_.end()) return nullptr;
'''),
('pipeline_warmer.Take(key, w.out,','pipeline_warmer.Take(key, vs_hash, ps ? ps_hash : 0, w.out,'),
('uint32_t Backend::TakeWarmCompiled() {','bool Backend::HoldStart() { return impl_->pipeline_warmer.HoldStart(); }\n\nuint32_t Backend::TakeWarmCompiled() {'),
])
edit('backend.h',[('  uint32_t TakeWarmCompiled();\n','  uint32_t TakeWarmCompiled();\n  // True while the game should not start yet: the start-up gate\'s pipelines are compiling.\n  bool HoldStart();\n')])
edit('renderer.cpp',[
('      Present(frame);\n      AbRecord(presented);\n','''      if (!started_game_) {
        started_game_ = true;
        const auto since = std::chrono::steady_clock::now();
        holding_ = true;
        if (backend_ok_) menu::SetPreparing(backend_.Preparing());
        while (backend_ok_ && backend_.HoldStart()) {
          Present(frame);  // the progress screen only: the game's frame is not drawn
          std::this_thread::sleep_for(std::chrono::milliseconds(30));
        }
        holding_ = false;
        menu::SetPreparing(0);
        REXLOG_INFO("[native] game start held for its pipelines: {:.1f} s, {} left",
                    std::chrono::duration<double>(std::chrono::steady_clock::now() - since).count(),
                    backend_ok_ ? backend_.Preparing() : 0);
      }
      Present(frame);
      AbRecord(presented);
'''),
('    plume::RenderTexture* front = backend_ok_ && !no_backend\n','    plume::RenderTexture* front = backend_ok_ && !no_backend && !holding_\n'),
('    if (REXCVAR_GET(gtav_native_early_fence) && !(backend_ok_ && backend_.Dumping()) &&\n','    if (REXCVAR_GET(gtav_native_early_fence) && !holding_ && !(backend_ok_ && backend_.Dumping()) &&\n'),
('    if (interval > kHitchMs && backend_ok_) {\n','    if (interval > kHitchMs && backend_ok_ && !holding_) {\n'),
('  std::thread thread_;\n','  std::thread thread_;\n  bool started_game_ = false, holding_ = false;  // render thread: the wait before the first frame\n'),
])
edit('menu.h',[('void OnEscape();\n','void OnEscape();\n// The screen before the game starts: `total` shaders to prepare, Frame gets how many are left (0: over).\nvoid SetPreparing(uint32_t total);\n')])
edit('menu.cpp',[
('ImDrawData* Frame(uint32_t w,','''uint32_t g_preparing = 0;  // render thread
std::chrono::steady_clock::time_point g_preparing_since;
void SetPreparing(uint32_t total) {
  g_preparing = total;
  g_preparing_since = std::chrono::steady_clock::now();
}

void DrawPreparing(ImDrawList* dl, float w, float h, uint32_t left) {
  const uint32_t done = g_preparing - std::min(left, g_preparing);
  const double s = std::chrono::duration<double>(std::chrono::steady_clock::now() - g_preparing_since).count();
  char count[96], time[64] = "";
  std::snprintf(count, sizeof(count), "Preparing shaders: %u of %u", done, g_preparing);
  if (done >= 50 && s > 5) std::snprintf(time, sizeof(time), "About %.0f min left", std::ceil(s / done * left / 60));
  dl->AddRectFilled(ImVec2(0, 0), ImVec2(w, h), IM_COL32(0, 0, 0, 255));
  float y = h * 0.40f;
  auto line = [&](const char* text, ImU32 color) {
    dl->AddText(ImVec2((w - ImGui::CalcTextSize(text).x) * 0.5f, y), color, text);
    y += ImGui::GetFontSize() * 1.6f;
  };
  line(count, IM_COL32(255, 255, 255, 255));
  const float x0 = w * 0.25f, x1 = w * 0.75f, bar = 10.0f * g_scale;
  dl->AddRectFilled(ImVec2(x0, y), ImVec2(x1, y + bar), IM_COL32(60, 60, 60, 255), bar * 0.5f);
  if (done) dl->AddRectFilled(ImVec2(x0, y), ImVec2(x0 + (x1 - x0) * float(done) / float(g_preparing), y + bar), IM_COL32(110, 200, 110, 255), bar * 0.5f);
  y += bar + ImGui::GetFontSize();
  line("Long the first time, short after that. Keep the app open.", IM_COL32(180, 180, 180, 255));
  line(time, IM_COL32(180, 180, 180, 255));
}

ImDrawData* Frame(uint32_t w,'''),
('  if (touch_overlay) touch::Draw(','  if (g_preparing) DrawPreparing(ImGui::GetForegroundDrawList(), float(w), float(h), pending_shaders);\n  else if (touch_overlay) touch::Draw('),
('  if (!g_open && !touch_overlay && !pending_shaders && notice.empty()) return nullptr;','  if (!g_open && !touch_overlay && !pending_shaders && !g_preparing && notice.empty()) return nullptr;'),
('  if (pending_shaders) {\n','  if (pending_shaders && !g_preparing) {\n'),
])

# The assistant: an "AI" button opens one line to type in; the phone's own model (libgtavai.dylib, gtavai.swift) turns the
# request into the commands of cheats/rules.txt, or the mod's word list does (cheats/main.lua, understand).
chaos=(here/'lib/chaos_effects.lua').read_text(); rules=(here/'rules.txt').read_text(); assert ')MOD"' not in chaos+rules
edit('menu.h',[('void OpenCheats();','void OpenAsk();     // the assistant\'s line (touch_controls.cpp)\nvoid OpenCheats();')])
edit('touch_controls.cpp',[
('enum Kind { kButton, kTrigger, kMenu, kDpad, kCheats };','enum Kind { kButton, kTrigger, kMenu, kDpad, kCheats, kAsk };'),
('    {"Cheat", kCheats, 0, false, 0.0f, 0.05f, 0.036f},  // the cheats panel (right of Start)\n',
 '    {"Cheat", kCheats, 0, false, 0.0f, 0.05f, 0.036f},  // the cheats panel (right of Start)\n    {"AI", kAsk, 0, false, 0.0f, 0.05f, 0.036f},  // ask the assistant (right of Cheat)\n'),
('  if (c.kind == kCheats) return w * 0.5f + 0.30f * s * h;\n','  if (c.kind == kCheats) return w * 0.5f + 0.30f * s * h;\n  if (c.kind == kAsk) return w * 0.5f + 0.45f * s * h;\n'),
('    if (!g_editing && f.owner >= 0 && kControls[f.owner].kind == kCheats) {\n','''    if (!g_editing && f.owner >= 0 && kControls[f.owner].kind == kAsk) {
      menu::OpenAsk();
      return true;
    }
    if (!g_editing && f.owner >= 0 && kControls[f.owner].kind == kCheats) {
'''),
])
edit('menu.cpp',[
('void InstallCheats() {\n','const char kCheatsChaos[] = R"MOD('+chaos+')MOD";\nconst char kAskRules[] = R"MOD('+rules+''')MOD";
void InstallCheats() {
'''),
('  std::filesystem::create_directories(dir, ec);\n  for (const auto& [name, want] : {std::pair{"mod.ini", kCheatsIni}, std::pair{"main.lua", kCheatsLua}}) {\n',
 '  std::filesystem::create_directories(dir / "lib", ec);\n  for (const auto& [name, want] : {std::pair{"mod.ini", std::string(kCheatsIni)}, std::pair{"main.lua", std::string(kCheatsLua)},\n                                   std::pair{"lib/chaos_effects.lua", std::string(kCheatsChaos)}}) {\n'),
('void BuildCheats() {\n','''// --- the assistant ---
std::atomic<uint32_t> g_ask_id{0};  // the request being answered (0: none); whoever clears it answers it
std::mutex g_ask_mutex;
std::string g_ask_text;  // that request
bool g_ask = false, g_ask_focus = false;
char g_ask_input[200] = "";

// What goes into the line of Lua: letters, digits, '_' and single spaces.
std::string PlainWords(const std::string& text) {
  std::string out;
  for (unsigned char c : text) {
    if (c < 128 && (std::isalnum(c) || c == '_')) out += char(c);
    else if (c != '\\'' && c < 128 && !out.empty() && out.back() != ' ') out += ' ';
  }
  while (!out.empty() && out.back() == ' ') out.pop_back();
  return out.substr(0, 200);
}

// `answer`: the model's command lines; null: it could not answer, the mod's word list takes the request.
void AskDone(uint32_t id, const char* answer, const char* why) {
  if (!id || !g_ask_id.compare_exchange_strong(id, 0)) return;  // (the time limit was first)
  std::string shown;
  int sent = 0;
  if (answer) {
    std::istringstream in(answer);
    for (std::string line; std::getline(in, line) && sent < 8;) {
      if (line.rfind("say ", 0) == 0) {
        shown = line.substr(4, 160);
        sent++;
        continue;
      }
      line = PlainWords(line);
      if (line.empty()) continue;
      Cheat(line);
      shown += (shown.empty() ? "AI: " : ", ") + line;
      sent++;
    }
  }
  REXLOG_INFO("[native] assistant: {}", answer ? shown : std::string("word list (") + (why ? why : "") + ")");
  if (!sent) {
    std::lock_guard lock(g_ask_mutex);
    Cheat("text " + PlainWords(g_ask_text));
    shown = "OK (simple mode)";
  }
  SetNotice(shown, 4.0);
}

using AskFn = void (*)(uint32_t, const char*, const char*, void (*)(uint32_t, const char*, const char*));
void* AskLibrary() {
#if defined(__APPLE__) && TARGET_OS_IPHONE
  static void* const library = []() -> void* {
    char exe[4096];
    uint32_t size = sizeof(exe);
    if (_NSGetExecutablePath(exe, &size) != 0) return nullptr;
    void* lib = dlopen((std::filesystem::path(exe).parent_path() / "libgtavai.dylib").c_str(), RTLD_NOW);
    if (!lib) REXLOG_WARN("[native] assistant: no model library: {}", dlerror());
    return lib;
  }();
  return library;
#else
  return nullptr;
#endif
}
AskFn AskModel() {
#if defined(__APPLE__) && TARGET_OS_IPHONE
  if (void* lib = AskLibrary()) return AskFn(dlsym(lib, "gtav_ai_ask"));
#endif
  return nullptr;
}
void WarmModel() {
#if defined(__APPLE__) && TARGET_OS_IPHONE
  if (void* lib = AskLibrary())
    if (auto warm = reinterpret_cast<void (*)(const char*)>(dlsym(lib, "gtav_ai_warm"))) warm(kAskRules);
#endif
}

void Ask(const std::string& request) {
  static uint32_t last = 0;
  const uint32_t id = ++last;
  {
    std::lock_guard lock(g_ask_mutex);
    g_ask_text = request;
  }
  g_ask_id = id;
  REXLOG_INFO("[native] assistant asked: {}", request);
  SetNotice("Thinking...", 15.0);
  const AskFn model = AskModel();
  if (!model) return AskDone(id, nullptr, "no model");
  std::thread([id] {  // the game does not wait, and the request is never lost
    std::this_thread::sleep_for(std::chrono::seconds(15));
    AskDone(id, nullptr, "no answer in 15 s");
  }).detach();
  model(id, request.c_str(), kAskRules, AskDone);
}

void BuildAsk() {
  const ImVec2 display = ImGui::GetIO().DisplaySize;
  ImGui::SetNextWindowPos(ImVec2(display.x * 0.5f, display.y * 0.02f), ImGuiCond_Always, ImVec2(0.5f, 0.0f));
  ImGui::SetNextWindowSize(ImVec2(std::min(display.x * 0.8f, 760.0f * g_scale), 0.0f), ImGuiCond_Always);
  ImGui::Begin("Ask", nullptr, ImGuiWindowFlags_NoTitleBar | ImGuiWindowFlags_NoMove | ImGuiWindowFlags_NoResize |
                                   ImGuiWindowFlags_NoCollapse | ImGuiWindowFlags_NoSavedSettings);
  const float button = 90.0f * g_scale, gap = ImGui::GetStyle().ItemSpacing.x;
  ImGui::SetNextItemWidth(ImGui::GetContentRegionAvail().x - 2 * (button + gap));
  if (std::exchange(g_ask_focus, false)) {
    ImGui::SetKeyboardFocusHere();
    WarmModel();
  }
  bool send = ImGui::InputTextWithHint("##ask", "Ask for anything, e.g. put me on a platform high up", g_ask_input,
                                       sizeof(g_ask_input), ImGuiInputTextFlags_EnterReturnsTrue);
  ImGui::SameLine();
  send |= ImGui::Button("Do it", ImVec2(button, 0.0f));
  ImGui::SameLine();
  if (ImGui::Button("Close", ImVec2(button, 0.0f))) g_open = false;
  ImGui::End();
  if (send && g_ask_input[0]) {
    Ask(g_ask_input);
    g_ask_input[0] = 0;
    g_open = false;
  }
}

void BuildCheats() {
'''),
('  if (g_cheats) return BuildCheats();\n','  if (g_ask) return BuildAsk();\n  if (g_cheats) return BuildCheats();\n'),
('void OpenCheats() {\n','''void OpenAsk() {
  {
    std::lock_guard lock(g_input_mutex);
    g_input.clear();
  }
  g_ask = g_ask_focus = true;
  g_open = true;
}
void OpenCheats() {
  g_ask = false;
'''),
('  if (!g_open) g_cheats = false;\n','  if (!g_open) g_cheats = g_ask = false;\n'),
('#include <cmath>\n','#include <cmath>\n#include <cctype>\n#include <sstream>\n#include <thread>\n#include <utility>\n#ifdef __APPLE__\n#include <TargetConditionals.h>\n#include <dlfcn.h>\n#include <mach-o/dyld.h>\n#endif\n'),
])

# The log goes to the player's own computer: <app>/logserver.txt holds "address port path" (added when the ipa is packed, not
# in this repository; without the file nothing is sent). New log bytes only, every 5 s, over the home network.
SENDER=r'''
#if defined(__APPLE__) || defined(__linux__)
// One HTTP POST with time limits; true when the computer took it.
bool PostLog(const std::string& host, int port, const std::string& path, const std::string& body) {
  const int fd = socket(AF_INET, SOCK_STREAM, 0);
  if (fd < 0) return false;
  sockaddr_in to{};
  to.sin_family = AF_INET;
  to.sin_port = htons(uint16_t(port));
  int flags = 0;
#ifdef __APPLE__
  int one = 1;
  setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &one, sizeof(one));
#else
  flags = MSG_NOSIGNAL;
#endif
  const timeval limit{5, 0};
  setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &limit, sizeof(limit));
  setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &limit, sizeof(limit));
  fcntl(fd, F_SETFL, O_NONBLOCK);  // connect has no time limit of its own on iOS
  bool ok = inet_pton(AF_INET, host.c_str(), &to.sin_addr) == 1;
  if (ok && connect(fd, reinterpret_cast<sockaddr*>(&to), sizeof(to)) != 0) {
    pollfd p{fd, POLLOUT, 0};
    int error = 0;
    socklen_t size = sizeof(error);
    ok = errno == EINPROGRESS && poll(&p, 1, 3000) == 1 && getsockopt(fd, SOL_SOCKET, SO_ERROR, &error, &size) == 0 && !error;
  }
  fcntl(fd, F_SETFL, 0);
  const std::string all = "POST " + path + " HTTP/1.0\r\nHost: " + host + "\r\nContent-Length: " + std::to_string(body.size()) +
                          "\r\n\r\n" + body;
  for (size_t at = 0; ok && at < all.size();) {
    const auto n = send(fd, all.data() + at, all.size() - at, flags);
    if (n <= 0) ok = false; else at += size_t(n);
  }
  char reply[13] = "";  // "HTTP/1.0 200"
  ok = ok && recv(fd, reply, 12, MSG_WAITALL) == 12 && !std::strcmp(reply + 8, " 200");
  close(fd);
  return ok;
}

// Sends what the log has past the place noted in `mark`; false: nothing new or not taken.
bool SendNewLog(const std::filesystem::path& log, const std::filesystem::path& mark, const std::string& host, int port,
                const std::string& path) {
  uint64_t sent = 0;
  std::ifstream(mark) >> sent;
  std::ifstream in(log, std::ios::binary | std::ios::ate);
  if (!in) return false;
  const uint64_t size = uint64_t(in.tellg());
  if (size < sent) sent = 0;  // a new file (the old one was full)
  if (size == sent) return false;
  std::string body(size_t(std::min<uint64_t>(size - sent, 256 << 10)), 0);
  in.seekg(std::streamoff(sent));
  if (!in.read(body.data(), std::streamsize(body.size())) || !PostLog(host, port, path, body)) return false;
  std::ofstream(mark, std::ios::trunc) << sent + body.size();
  return true;
}
#endif

void StartLogSender() {
#if defined(__APPLE__) && TARGET_OS_IPHONE
  static std::atomic<bool> started{false};
  if (started.exchange(true)) return;
  char exe[4096];
  uint32_t size = sizeof(exe);
  if (_NSGetExecutablePath(exe, &size) != 0) return;
  std::ifstream in(std::filesystem::path(exe).parent_path() / "logserver.txt");
  std::string host, path;
  int port = 0;
  if (!(in >> host >> port >> path)) return;
  std::thread([=] {
    pthread_set_qos_class_self_np(QOS_CLASS_UTILITY, 0);
    for (;;) {
      while (SendNewLog(LogPath("gtav.log"), LogPath("sent.txt"), host, port, path)) {}
      std::this_thread::sleep_for(std::chrono::seconds(5));
    }
  }).detach();
#endif
}

'''
edit('menu.cpp',[
('void LoadSettings() {\n  InstallCheats();\n',SENDER+'void LoadSettings() {\n  InstallCheats();\n  StartLogSender();\n'),
('#include <cctype>\n','#include <cctype>\n#include <cstring>\n#ifndef _WIN32\n#include <arpa/inet.h>\n#include <fcntl.h>\n#include <netinet/in.h>\n#include <poll.h>\n#include <pthread.h>\n#include <sys/socket.h>\n#include <sys/time.h>\n#include <unistd.h>\n#include <cerrno>\n#endif\n'),
])
# Cooler: without a limit the GPU was busy all the time for ~43 fps. 40 at most, the Xbox's 30 while iOS says the phone is warm.
edit('../frame_limit.cpp',[
('REXCVAR_DEFINE_BOOL(gtav_vehicle_30fps,','''REXCVAR_DEFINE_BOOL(gtav_cool, true, "GTAV",
                    "iPhone: at most 40 fps, and 30 while the phone is warm (until it has been cool for a minute)");
REXCVAR_DEFINE_BOOL(gtav_vehicle_30fps,'''),
('  if (limit == 30) {\n','  if (const int cool = CoolLimit(); cool && (limit <= 0 || limit > cool)) limit = cool;\n  if (limit == 30) {\n'),
('namespace gtav { void RadarZoomFrame(','''#if defined(__APPLE__)
#include <TargetConditionals.h>
#endif
#if defined(__APPLE__) && TARGET_OS_IPHONE
extern "C" int gtav_ios_thermal_state();  // ios_setup.mm: 0 nominal .. 3 critical
#endif
// The highest frame rate for the phone's temperature (0: no limit), looked up once a second.
static int CoolLimit() {
#if defined(__APPLE__) && TARGET_OS_IPHONE
  if (!REXCVAR_GET(gtav_cool)) return 0;
  static std::chrono::steady_clock::time_point checked, warm;
  static int limit = 40;
  const auto now = std::chrono::steady_clock::now();
  if (now - checked < std::chrono::seconds(1)) return limit;
  checked = now;
  const int state = gtav_ios_thermal_state();
  if (state > 0) warm = now;
  const int want = warm.time_since_epoch().count() && now - warm < std::chrono::seconds(60) ? 30 : 40;
  if (want != limit) REXLOG_INFO("[native] heat: thermal state {}, at most {} fps now", state, want);
  return limit = want;
#else
  return 0;
#endif
}

namespace gtav { void RadarZoomFrame('''),
])

# The iPhone's keyboard was never opened (the text input code was for computers only), and the assistant's line was under the
# Menu button, which took its taps.
edit('renderer.cpp',[
('  void RetireAll() {\n','''#if defined(__APPLE__) && TARGET_OS_IPHONE
  // Opens the phone's keyboard while the menu has a text field in use.
  static inline std::atomic<bool> keyboard_wanted_{false};
  void UpdateKeyboard() {
    const bool want = menu::WantsText();
    if (!window_ || want == keyboard_wanted_.load()) return;
    keyboard_wanted_ = want;
    SDL_RunOnMainThread(
        [](void* w) {
          auto* window = static_cast<SDL_Window*>(w);
          if (!keyboard_wanted_.load()) {
            SDL_StopTextInput(window);
            return;
          }
          SDL_SetHint(SDL_HINT_ENABLE_SCREEN_KEYBOARD, "1");
          const SDL_Rect top{0, 0, 100, 40};  // the field is at the top: the picture must not move up
          SDL_SetTextInputArea(window, &top, 0);
          const SDL_PropertiesID props = SDL_CreateProperties();
          SDL_SetBooleanProperty(props, SDL_PROP_TEXTINPUT_AUTOCORRECT_BOOLEAN, false);
          SDL_SetNumberProperty(props, SDL_PROP_TEXTINPUT_CAPITALIZATION_NUMBER, SDL_CAPITALIZE_NONE);
          SDL_SetBooleanProperty(props, SDL_PROP_TEXTINPUT_MULTILINE_BOOLEAN, false);
          const bool ok = SDL_StartTextInputWithProperties(window, props);
          SDL_DestroyProperties(props);
          REXLOG_INFO("[native] keyboard: {}", ok ? "opened" : SDL_GetError());
        },
        window_, false);
  }
#endif

  void RetireAll() {
'''),
('    UpdateMouseLock();\n#endif\n    if (vsync_','    UpdateMouseLock();\n#endif\n#if defined(__APPLE__) && TARGET_OS_IPHONE\n    UpdateKeyboard();\n#endif\n    if (vsync_'),
])
edit('menu.cpp',[('  ImGui::SetNextWindowPos(ImVec2(display.x * 0.5f, display.y * 0.02f), ImGuiCond_Always, ImVec2(0.5f, 0.0f));\n',
 '  ImGui::SetNextWindowPos(ImVec2(display.x * 0.5f, touch::MenuButtonBottom(display.y) + display.y * 0.015f), ImGuiCond_Always, ImVec2(0.5f, 0.0f));\n')])

# A warm phone: at 30 fps the GPU was still busy 31 ms of every 33. Fewer pixels from the next start on. Only below 1.0: those
# use the same pipelines whatever the scale.
edit('backend.cpp',[('    rs = float(std::clamp(REXCVAR_GET(gtav_native_render_scale), 0.5, 2.0));\n','''    rs = float(std::clamp(REXCVAR_GET(gtav_native_render_scale), 0.5, 2.0));
#if defined(__APPLE__) && TARGET_OS_IPHONE
    if (rs < 1.0f && gtav_ios_thermal_state() > 0) rs = std::min(rs, 0.65f);
#endif
'''),
('REXCVAR_DEFINE_DOUBLE(gtav_native_render_scale,','''#if defined(__APPLE__) && TARGET_OS_IPHONE
extern "C" int gtav_ios_thermal_state();  // ios_setup.mm: 0 nominal .. 3 critical
#endif
REXCVAR_DEFINE_DOUBLE(gtav_native_render_scale,''')])

# Heroes: cheats/heroes.txt lists them (group;Name/other names;colour;passive powers;4 x Label=power); lib/heroes.lua does the
# powers. Here: the page to pick one, finding one in a request to the assistant, and four buttons while one is on.
heroes=(here/'heroes.txt').read_text(); hero_lua=(here/'lib/heroes.lua').read_text()
# moves.lua: body clips, hands and effects of every power; move_list.lua is made by mkmoves.py from the research
moves=(here/'lib/moves.lua').read_text(); move_list=(here/'lib/move_list.lua').read_text(); gait=(here/'lib/gait.lua').read_text(); gait_list=(here/'lib/gait_list.lua').read_text(); assert ')MOD"' not in heroes+hero_lua+moves+move_list+gait+gait_list and ']==]' not in heroes
edit('menu.h',[('void OpenAsk(); ','''// The hero's power buttons (touch_controls.cpp): power 0..3; the label is null while no hero is on.
const char* PowerLabel(int power);
void UsePower(int power);
void OpenAsk(); ''')])
edit('menu.cpp',[
('const char kCheatsChaos[] = ','const char kHeroes[] = R"MOD('+heroes+')MOD";\nconst char kHeroesLua[] = R"MOD('+hero_lua+')MOD";\nconst char kMoves[] = R"MOD('+moves+')MOD";\nconst char kMoveList[] = R"MOD('+move_list+')MOD";\nconst char kGait[] = R"MOD('+gait+')MOD";\nconst char kGaitList[] = R"MOD('+gait_list+')MOD";\nconst char kCheatsChaos[] = '),
('std::pair{"lib/chaos_effects.lua", std::string(kCheatsChaos)}}) {\n','''std::pair{"lib/chaos_effects.lua", std::string(kCheatsChaos)},
                                   std::pair{"lib/heroes.lua", std::string(kHeroesLua)},
                                   std::pair{"lib/moves.lua", std::string(kMoves)},
                                   std::pair{"lib/move_list.lua", std::string(kMoveList)},
                                   std::pair{"lib/gait.lua", std::string(kGait)},
                                   std::pair{"lib/gait_list.lua", std::string(kGaitList)},
                                   std::pair{"lib/hero_list.lua", "return [==[" + std::string(kHeroes) + "]==]\\n"}}) {
'''),
('''// The names are ours (no quotes in them): they go into a line of Lua as they are.
void Cheat(const std::string& what) {
''','''// --- heroes ---
struct Hero {
  char group;                     // S: superhero, A: anime
  std::string name;               // as shown
  std::vector<std::string> keys;  // its names in small letters and digits only; the first is what the mod knows it by
  std::string labels[4];
};
std::string HeroKey(const std::string& name) {
  std::string key;
  for (unsigned char c : name)
    if (c < 128 && std::isalnum(c)) key += char(std::tolower(c));
  return key;
}
const std::vector<Hero>& Heroes() {
  static const std::vector<Hero> all = [] {
    std::vector<Hero> out;
    std::istringstream in(kHeroes);
    for (std::string line; std::getline(in, line);) {
      std::istringstream fields(line);
      std::string group, names, skip, power;
      std::getline(fields, group, ';');
      std::getline(fields, names, ';');
      std::getline(fields, skip, ';');
      std::getline(fields, skip, ';');
      Hero h{group[0], names.substr(0, names.find('/')), {}, {}};
      std::istringstream each(names);
      for (std::string n; std::getline(each, n, '/');) h.keys.push_back(HeroKey(n));
      for (auto& label : h.labels) {
        std::getline(fields, power, ';');
        label = power.substr(0, power.find('='));
      }
      out.push_back(h);
    }
    return out;
  }();
  return all;
}
int FindHero(const std::string& name) {
  const std::string key = HeroKey(name);
  for (size_t i = 0; i < Heroes().size(); i++)
    for (const auto& k : Heroes()[i].keys)
      if (k == key) return int(i);
  return -1;
}
std::atomic<int> g_hero{-1};  // the hero that is on

// A hero named in a request ("make me goku and give me an rpg"): its number, and in `rest` what else was asked; -1: none.
// Many names are common words (storm, flash): only after "be", "me", ... or as the whole request counts.
int HeroInRequest(const std::string& request, std::string& rest) {
  std::vector<std::string> w;
  std::istringstream in(request);
  for (std::string word; in >> word;) w.push_back(HeroKey(word));
  const auto any = [](const std::string& s, std::initializer_list<const char*> of) {
    return std::any_of(of.begin(), of.end(), [&](const char* o) { return s == o; });
  };
  const auto join = [&w](size_t from, size_t to) {
    std::string s;
    for (size_t i = from; i < to; i++) s += (s.empty() ? "" : " ") + w[i];
    return s;
  };
  for (size_t at = 0; at < w.size(); at++) {
    size_t before = at;  // the word before the name, "the" left out
    while (before > 0 && any(w[before - 1], {"the", "a", "an"})) before--;
    const bool asked = before > 0 && any(w[before - 1], {"be", "become", "into", "as", "me", "like", "am", "im", "hero", "play", "use"});
    for (size_t n = std::min<size_t>(4, w.size() - at); n > 0; n--) {
      std::string key;
      for (size_t i = 0; i < n; i++) key += w[at + i];
      const int hero = FindHero(key);
      size_t next = at + n;
      const bool powers = next < w.size() && any(w[next], {"power", "powers", "mode", "abilities", "ability"});
      if (hero < 0 || !(asked || (at == 0 && (powers || next == w.size())))) continue;
      if (powers) next++;
      size_t first = at;  // "... and make me goku": what comes before that "and" stays
      while (first > 0 && !any(w[first], {"and", "then"})) first--;
      rest = join(0, first);
      if (next < w.size() && any(w[next], {"and", "then", "with"})) rest += (rest.empty() ? "" : " and ") + join(next + 1, w.size());
      return hero;
    }
  }
  return -1;
}

// The names are ours (no quotes in them): they go into a line of Lua as they are.
void Cheat(std::string what) {
  if (what.rfind("hero ", 0) == 0) {
    const int hero = FindHero(what.substr(5));
    g_hero = hero;
    what = "hero " + (hero < 0 ? std::string("OFF") : Heroes()[size_t(hero)].keys[0]);
  }
  if (what == "stop") g_hero = -1;
'''),
('void Ask(const std::string& request) {\n','''void Ask(std::string request) {
  const std::string plain = PlainWords(request);
  std::string rest;
  if (const int hero = HeroInRequest(plain, rest); hero >= 0) {  // no need to think about that
    REXLOG_INFO("[native] assistant: hero {} ({})", Heroes()[size_t(hero)].name, request);
    Cheat("hero " + Heroes()[size_t(hero)].keys[0]);
    if (rest.empty()) return;
    request = rest;
  } else if (const std::string key = HeroKey(plain); key.find("herooff") != key.npos || key.find("nopowers") != key.npos ||
                                                     key.find("powersoff") != key.npos || key.find("backtonormal") != key.npos) {
    return Cheat("stop");
  }
'''),
('void BuildCheats() {\n','''bool g_heroes = false;  // the cheats panel shows the heroes
void BuildHeroes() {
  static char group = 'S';
  const ImVec2 display = ImGui::GetIO().DisplaySize;
  const ImGuiStyle& style = ImGui::GetStyle();
  const float top = touch::MenuButtonBottom(display.y) + display.y * 0.01f;
  ImGui::SetNextWindowPos(ImVec2(display.x * 0.5f, top), ImGuiCond_Always, ImVec2(0.5f, 0.0f));
  ImGui::SetNextWindowSize(ImVec2(std::min(display.x * 0.94f, 800.0f * g_scale), display.y - top - 2.0f * g_scale), ImGuiCond_Always);
  ImGui::Begin("Heroes", nullptr, ImGuiWindowFlags_NoTitleBar | ImGuiWindowFlags_NoMove | ImGuiWindowFlags_NoResize |
                                      ImGuiWindowFlags_NoCollapse | ImGuiWindowFlags_NoSavedSettings);
  // 50 to a group: ten rows of five under the top row, all on the screen at once.
  const ImVec2 room = ImGui::GetContentRegionAvail();
  const ImVec2 size((room.x - 4.0f * style.ItemSpacing.x) / 5.0f, (room.y - 10.0f * style.ItemSpacing.y) / 11.0f);
  const auto button = [&](const char* label, bool lit) {
    if (lit) ImGui::PushStyleColor(ImGuiCol_Button, ImVec4(0.10f, 0.55f, 0.20f, 1.0f));
    const bool pressed = ImGui::Button(label, size);
    if (lit) ImGui::PopStyleColor();
    return pressed;
  };
  if (button("Superheroes", group == 'S')) group = 'S';
  ImGui::SameLine();
  if (button("Anime", group == 'A')) group = 'A';
  ImGui::SameLine();
  if (button("Hero off", false)) Cheat("hero OFF");
  ImGui::SameLine();
  if (button("Back", false)) g_heroes = false;
  ImGui::SameLine();
  if (button("Close", false)) g_open = false;
  int n = 0;
  for (size_t i = 0; i < Heroes().size(); i++) {
    const Hero& h = Heroes()[i];
    if (h.group != group) continue;
    if (n++ % 5) ImGui::SameLine();
    if (button(h.name.c_str(), g_hero == int(i))) {
      Cheat("hero " + h.keys[0]);
      g_open = false;
    }
  }
  ImGui::End();
}

void BuildCheats() {
  if (g_heroes) return BuildHeroes();
'''),
('  ImGui::SameLine(ImGui::GetWindowContentRegionMax().x - width);\n  if (ImGui::Button("Close", size)) g_open = false;\n  if (!state.empty()) ImGui::BeginDisabled();\n',
'''  ImGui::SameLine(ImGui::GetWindowContentRegionMax().x - 2.0f * width - gap);
  if (!state.empty()) ImGui::BeginDisabled();
  if (ImGui::Button("Heroes (100)", size)) g_heroes = true;
  if (!state.empty()) ImGui::EndDisabled();
  ImGui::SameLine();
  if (ImGui::Button("Close", size)) g_open = false;
  if (!state.empty()) ImGui::BeginDisabled();
'''),
('void OpenCheats() {\n  g_ask = false;\n','''const char* PowerLabel(int power) {
  const int hero = g_hero;
  return hero < 0 ? nullptr : Heroes()[size_t(hero)].labels[power].c_str();
}
void UsePower(int power) {
  if (const int hero = g_hero; hero >= 0) Cheat("power " + Heroes()[size_t(hero)].keys[0] + " " + std::to_string(power + 1));
}
void OpenCheats() {
  g_ask = g_heroes = false;
'''),
('#include <sstream>\n','#include <initializer_list>\n#include <sstream>\n#include <vector>\n'),
])
edit('touch_controls.cpp',[
('kCheats, kAsk };','kCheats, kAsk, kPower };'),
('    {"AI", kAsk, 0, false, 0.0f, 0.05f, 0.036f},  // ask the assistant (right of Cheat)\n','''    {"AI", kAsk, 0, false, 0.0f, 0.05f, 0.036f},  // ask the assistant (right of Cheat)
    {"P1", kPower, 0, false, -0.24f, 0.41f, 0.054f},  // the hero's powers: only there while a hero is on
    {"P2", kPower, 0, false, -0.10f, 0.41f, 0.054f},
    {"P3", kPower, 0, false, -0.22f, 0.545f, 0.054f},
    {"P4", kPower, 0, false, -0.085f, 0.545f, 0.054f},
'''),
('int Hit(float x, float y, float w, float h) {\n  for (int i = 0; i < kControlCount; i++) {\n','''// The hero's name for a power button; null: the button is not there (always there while moving buttons).
const char* PowerName(int i) {
  const char* name = menu::PowerLabel(kControls[i].label[1] - '1');
  return name || !g_editing ? name : kControls[i].label;
}

int Hit(float x, float y, float w, float h) {
  for (int i = 0; i < kControlCount; i++) {
    if (kControls[i].kind == kPower && !PowerName(i)) continue;
'''),
('    if (f.owner == kNone) f.owner = x <','    if (!g_editing && f.owner >= 0 && kControls[f.owner].kind == kPower) menu::UsePower(kControls[f.owner].label[1] - \'1\');\n    if (f.owner == kNone) f.owner = x <'),
('    if (menu_open && kControls[i].kind != kMenu) continue;\n','''    if (menu_open && kControls[i].kind != kMenu) continue;
    const char* power = kControls[i].kind == kPower ? PowerName(i) : nullptr;
    if (kControls[i].kind == kPower && !power) continue;
'''),
('    const char* label = editing && kControls[i].kind == kMenu ?','''    if (power) {  // one or two lines, as large as fits
      const std::string name = power;
      const size_t space = name.find(' ');
      const std::string lines[2] = {name.substr(0, space), space == name.npos ? "" : name.substr(space + 1)};
      ImFont* font = ImGui::GetFont();
      const float wide = std::max(font->CalcTextSizeA(100.0f, FLT_MAX, 0.0f, lines[0].c_str()).x,
                                  font->CalcTextSizeA(100.0f, FLT_MAX, 0.0f, lines[1].c_str()).x);
      const float size = std::min(r * 0.6f, r * 1.6f / std::max(wide, 1.0f) * 100.0f);
      float y = c.y - size * (lines[1].empty() ? 0.5f : 1.0f);
      for (const auto& l : lines) {
        list->AddText(font, size, ImVec2(c.x - font->CalcTextSizeA(size, FLT_MAX, 0.0f, l.c_str()).x * 0.5f, y), text, l.c_str());
        y += size;
      }
      continue;
    }
    const char* label = editing && kControls[i].kind == kMenu ?'''),
])
