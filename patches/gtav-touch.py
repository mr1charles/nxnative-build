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
