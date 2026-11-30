#import <AppKit/AppKit.h>

#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <algorithm>
#include <string_view>

#define REAPERAPI_IMPLEMENT
#define REAPERAPI_MINIMAL
#define REAPERAPI_WANT_CountSelectedMediaItems
#define REAPERAPI_WANT_EnumProjects
#define REAPERAPI_WANT_GetExtState
#define REAPERAPI_WANT_GetItemFromPoint
#define REAPERAPI_WANT_GetMainHwnd
#define REAPERAPI_WANT_GetMediaItemTrack
#define REAPERAPI_WANT_GetMediaTrackInfo_Value
#define REAPERAPI_WANT_GetMousePosition
#define REAPERAPI_WANT_GetSelectedMediaItem
#define REAPERAPI_WANT_GetSetMediaItemInfo_String
#define REAPERAPI_WANT_GetSet_ArrangeView2
#define REAPERAPI_WANT_GetToggleCommandStateEx
#define REAPERAPI_WANT_IsMediaItemSelected
#define REAPERAPI_WANT_kbd_getTextFromCmd
#define REAPERAPI_WANT_Main_OnCommandEx
#define REAPERAPI_WANT_SectionFromUniqueID
#define REAPERAPI_WANT_SetExtState
#define REAPERAPI_WANT_SetCursorContext
#define REAPERAPI_WANT_SetMediaItemSelected
#define REAPERAPI_WANT_SetMediaTrackInfo_Value
#define REAPERAPI_WANT_SnapToGrid
#define REAPERAPI_WANT_TrackList_AdjustWindows
#define REAPERAPI_WANT_UpdateArrange
#define REAPERAPI_WANT_ValidatePtr2
#include "sdk/reaper_plugin_functions.h"

namespace {
constexpr auto ns = "AndreyNovikov.FolderItems";
constexpr auto proxyTag = "P_EXT:AndreyNovikov.CompactFolder";
constexpr auto previewType = "FOLDERITEMSPREVIEW";
constexpr int removeByFocus = 40697;
constexpr unsigned short backspaceKeyCode = 0x33;
constexpr unsigned short forwardDeleteKeyCode = 0x75;
constexpr auto editingModifiers = NSEventModifierFlagCommand | NSEventModifierFlagControl |
                                  NSEventModifierFlagOption | NSEventModifierFlagShift;
reaper_plugin_info_t* host = nullptr;
bool dispatching = false;
bool previewRegistered = false;
id mouseMonitor = nil;

// Projects saved in 1.4 can still contain this source. The worker converts
// these takes to ordinary empty MIDI while retaining the original item.
class LegacyFolderPreview final : public PCM_source {
  double duration = 0.0;
  bool available = true;

public:
  PCM_source* Duplicate() override { return new LegacyFolderPreview(*this); }
  bool IsAvailable() override { return available; }
  void SetAvailable(bool value) override { available = value; }
  const char* GetType() override { return previewType; }
  bool SetFileName(const char*) override { return false; }
  int GetNumChannels() override { return 1; }
  double GetSampleRate() override { return 48000.0; }
  double GetLength() override { return duration; }
  int PropertiesWindow(HWND) override { return 0; }
  void GetSamples(PCM_source_transfer_t* block) override {
    block->samples_out = 0;
    if (!block->samples || block->length <= 0 || block->nch <= 0) return;
    std::fill_n(block->samples, static_cast<size_t>(block->length)*block->nch, 0.0);
    block->samples_out = block->length;
  }
  void GetPeakInfo(PCM_source_peaktransfer_t* block) override {
    block->peaks_out = 0;
    block->extra_requested_data_out = 0;
    block->extra_requested_data_out2 = 0;
  }
  void Peaks_Clear(bool) override {}
  int PeaksBuild_Begin() override { return 0; }
  int PeaksBuild_Run() override { return 0; }
  void PeaksBuild_Finish() override {}

  void SaveState(ProjectStateContext* ctx) override { ctx->AddLine("PREVIEW %.17g", duration); }

  int LoadState(const char*, ProjectStateContext* ctx) override {
    char line[4096]{};
    while (!ctx->GetLine(line, sizeof line)) {
      if (line[0] == '>') return 0;
      if (std::strncmp(line, "PREVIEW ", 8) == 0) {
        const double value = std::strtod(line+8, nullptr);
        if (std::isfinite(value) && value > 0.0) duration = value;
      }
    }
    return -1;
  }
};

PCM_source* createFolderPreview(const char* type, int priority) {
  if (priority != 0 || std::strcmp(type, previewType) != 0) return nullptr;
  return new LegacyFolderPreview;
}

pcmsrc_register_t previewSource{createFolderPreview, nullptr, nullptr};

// Non-mouse modes replay the original command, including its timing and variant.
enum class Mode {
  other, selected, mouseLeft, mouseRight, mouseKeep, copy, cut, edit, paste
};

Mode modeFor(int command, KbdSectionInfo* section) {
  if (command == 42577) return Mode::mouseRight;
  switch (command) {
    case 40057: case 40060: case 40698: case 41383: return Mode::copy;
    case 40059: case 40699: case 41384: return Mode::cut;
    case 40006: case 40129: case 40130: case 40312: case 40697:
    case 41295: case 41296: case 42957:
      return Mode::edit;
    case 40058: case 41072: case 41221: case 41748: case 42398:
      return Mode::paste;
  }
  const char* raw = kbd_getTextFromCmd(command, section);
  if (!raw) return Mode::other;
  std::string_view label(raw);
  const bool native = label.rfind("Item: Split item", 0) == 0;
  const bool sws = label.rfind("SWS", 0) == 0 &&
    label.find("Split ") != label.npos && label.find("item") != label.npos;
  if (label == "SWS: Copy items/tracks/env (obey time selection/razor edit areas)")
    return Mode::copy;
  if (label == "SWS: Cut items/tracks/env (obey time selection/razor edit areas)")
    return Mode::cut;
  if (label == "SWS: Remove items/tracks/env, (obey time selection/razor edit areas)" ||
      label == "SWS/AW: Remove tracks/items/env, obeying time selection and leaving children")
    return Mode::edit;
  if (!native && !sws) return Mode::other;
  if (label.find("Split item under mouse cursor") == label.npos)
    return Mode::selected;
  if (label.find("select left") != label.npos) return Mode::mouseLeft;
  if (label.find("select right") != label.npos) return Mode::mouseRight;
  return Mode::mouseKeep;
}

bool isProxy(MediaItem* item) {
  char tag[32] = {};
  return item && GetSetMediaItemInfo_String(item, proxyTag, tag, false) &&
    std::strcmp(tag, "1") == 0;
}

NSWindow* mainWindow() {
  id main = (__bridge id)GetMainHwnd();
  if ([main isKindOfClass:[NSWindow class]]) return main;
  if ([main isKindOfClass:[NSView class]]) return [main window];
  return nil;
}

MediaItem* itemAtEvent(NSEvent* event) {
  NSWindow* window = [event window];
  if (!window || window != mainWindow()) return nullptr;
  const NSPoint screen = [window convertPointToScreen:[event locationInWindow]];
  return GetItemFromPoint(static_cast<int>(std::lround(screen.x)),
                          static_cast<int>(std::lround(screen.y)), true, nullptr);
}

NSEvent* expandFolderOnDoubleClick(NSEvent* event) {
  if ([event clickCount] != 2 || ([event modifierFlags] & editingModifiers) ||
      std::strcmp(GetExtState(ns, "enabled"), "1") != 0 ||
      std::strcmp(GetExtState(ns, "drag_active"), "1") == 0)
    return event;

  auto* item = itemAtEvent(event);
  if (!isProxy(item)) return event;
  auto* track = GetMediaItemTrack(item);
  if (!track || GetMediaTrackInfo_Value(track, "I_FOLDERDEPTH") <= 0 ||
      GetMediaTrackInfo_Value(track, "I_FOLDERCOMPACT") <= 0 ||
      !SetMediaTrackInfo_Value(track, "I_FOLDERCOMPACT", 0))
    return event;

  TrackList_AdjustWindows(false);
  UpdateArrange();
  return nil;
}

bool trySplit(KbdSectionInfo* section, int command) {
  if (dispatching || !section || (section->uniqueID != 0 && section->uniqueID != 100))
    return false;
  const auto mode = modeFor(command, section);
  if (mode == Mode::other || std::strcmp(GetExtState(ns, "enabled"), "1") != 0)
    return false;
  if (mode == Mode::copy || mode == Mode::cut) {
    SetExtState(ns, "folder_clipboard", "", false);
    SetExtState(ns, "folder_payload", "", false);
  }
  if (mode == Mode::paste && !*GetExtState(ns, "folder_clipboard"))
    return false;
  const auto dispatcher = std::atoi(GetExtState(ns, "dispatch_command"));
  auto* project = EnumProjects(-1, nullptr, 0);
  if (!project || dispatcher <= 0) return false;

  char guid[64] = {};
  double time = 0.0;
  if (mode == Mode::selected) {
    bool found = false;
    const int count = CountSelectedMediaItems(project);
    for (int i = 0; i < count && !found; ++i)
      found = isProxy(GetSelectedMediaItem(project, i));
    if (!found) {
      const char* label = kbd_getTextFromCmd(command, section);
      if (!label || !std::strstr(label, "razor edit")) return false;
    }
  } else if (mode == Mode::mouseLeft || mode == Mode::mouseRight ||
             mode == Mode::mouseKeep) {
    int x, y;
    GetMousePosition(&x, &y);
#ifdef FOLDER_ITEMS_QA_MOUSE
    // Inject the pointer coordinates into the test build, not the OS.
    std::sscanf(GetExtState(ns, "qa_mouse"), "%d %d", &x, &y);
#endif
    auto* item = GetItemFromPoint(x, y, true, nullptr);
    if (!isProxy(item) || !GetSetMediaItemInfo_String(item, "GUID", guid, false))
      return false;
    double end = 0.0;
    GetSet_ArrangeView2(project, false, x, x + 1, &time, &end);
    if (GetToggleCommandStateEx(0, 1157) == 1) time = SnapToGrid(project, time);
    if (!std::isfinite(time)) return false;
  }

  char request[160];
  std::snprintf(request, sizeof request, "%d|%d|%.17g|%s",
                command, static_cast<int>(mode), time, guid);
  dispatching = true;
  SetExtState(ns, "split_request", request, false);
  SetExtState(ns, "split_handled", "", false);
  Main_OnCommandEx(dispatcher, 0, project);
  const bool handled = std::strcmp(GetExtState(ns, "split_handled"), "1") == 0;
  SetExtState(ns, "split_request", "", false);
  dispatching = false;
  return handled;
}

bool mainHook(int command, int) {
  if (dispatching) return false;
  return trySplit(SectionFromUniqueID(0), command);
}

bool keyboardHook(KbdSectionInfo* section, int command, int, int, int, HWND) {
  return trySplit(section, command);
}

NSEvent* handleAppEvent(NSEvent* event) {
  static ReaProject* pressedProject = nullptr;
  static MediaItem* pressedBlock = nullptr;
  static NSPoint pressedPoint{};
  const auto type = [event type];
  if (type == NSEventTypeLeftMouseDown) {
    pressedBlock = nullptr;
    if ([event clickCount] == 2) return expandFolderOnDoubleClick(event);
    if ([event clickCount] == 1 && !([event modifierFlags] & editingModifiers) &&
        std::strcmp(GetExtState(ns, "enabled"), "1") == 0) {
      auto* item = itemAtEvent(event);
      if (isProxy(item)) {
        pressedBlock = item;
        pressedProject = EnumProjects(-1, nullptr, 0);
        pressedPoint = [event locationInWindow];
      }
    }
    return event;
  }
  if (type == NSEventTypeLeftMouseUp) {
    auto* item = pressedBlock;
    pressedBlock = nullptr;
    if (!item || ([event modifierFlags] & editingModifiers) ||
        std::strcmp(GetExtState(ns, "enabled"), "1") != 0 ||
        std::strcmp(GetExtState(ns, "drag_active"), "1") == 0)
      return event;
    const NSPoint point = [event locationInWindow];
    if (std::abs(point.x-pressedPoint.x) > 3.0 || std::abs(point.y-pressedPoint.y) > 3.0 ||
        EnumProjects(-1, nullptr, 0) != pressedProject || itemAtEvent(event) != item ||
        !ValidatePtr2(pressedProject, item, "MediaItem*"))
      return event;
    if (!IsMediaItemSelected(item)) {
      for (int i = CountSelectedMediaItems(pressedProject)-1; i >= 0; --i)
        SetMediaItemSelected(GetSelectedMediaItem(pressedProject, i), false);
      SetMediaItemSelected(item, true);
      UpdateArrange();
    }
    SetCursorContext(1, nullptr);
    return event;
  }

  const auto keyCode = [event keyCode];
  NSString* characters = [event charactersIgnoringModifiers];
  const bool forwardDeleteCharacter = [characters length] == 1 &&
    [characters characterAtIndex:0] == NSDeleteFunctionKey;
  NSWindow* window = [event window] ?: [NSApp keyWindow];
  if ((keyCode != backspaceKeyCode && keyCode != forwardDeleteKeyCode && !forwardDeleteCharacter) ||
      ([event modifierFlags] & editingModifiers) ||
      !window || window != mainWindow() || std::strcmp(GetExtState(ns, "enabled"), "1") != 0)
    return event;
  NSResponder* responder = [window firstResponder];
  if ([responder isKindOfClass:[NSText class]] || [responder isKindOfClass:[NSTextField class]])
    return event;
  auto* project = EnumProjects(-1, nullptr, 0);
  if (!project) return event;
  const int count = CountSelectedMediaItems(project);
  bool selectedFolder = false;
  for (int i = 0; i < count && !selectedFolder; ++i)
    selectedFolder = isProxy(GetSelectedMediaItem(project, i));
  if (!selectedFolder) return event;
  return trySplit(SectionFromUniqueID(0), removeByFocus) ? nil : event;
}
}  // namespace

extern "C" REAPER_PLUGIN_DLL_EXPORT int REAPER_PLUGIN_ENTRYPOINT(
  REAPER_PLUGIN_HINSTANCE, reaper_plugin_info_t* info) {
  if (!info) {
    if (mouseMonitor) {
      [NSEvent removeMonitor:mouseMonitor];
      mouseMonitor = nil;
    }
    if (host) {
      host->Register("-hookcommand", reinterpret_cast<void*>(mainHook));
      host->Register("-hookcommand2", reinterpret_cast<void*>(keyboardHook));
      if (previewRegistered) host->Register("-pcmsrc", &previewSource);
    }
    return 0;
  }
  if (info->caller_version != REAPER_PLUGIN_VERSION || !info->GetFunc ||
      !info->Register || REAPERAPI_LoadAPI(info->GetFunc) != 0)
    return 0;
  if (!info->Register("<hookcommand", reinterpret_cast<void*>(mainHook)) &&
      !info->Register("hookcommand", reinterpret_cast<void*>(mainHook))) return 0;
  if (!info->Register("<hookcommand2", reinterpret_cast<void*>(keyboardHook)) &&
      !info->Register("hookcommand2", reinterpret_cast<void*>(keyboardHook))) {
    info->Register("-hookcommand", reinterpret_cast<void*>(mainHook));
    return 0;
  }
  host = info;
  previewRegistered = info->Register("pcmsrc", &previewSource) != 0;
  mouseMonitor = [NSEvent addLocalMonitorForEventsMatchingMask:NSEventMaskLeftMouseDown |
                                                             NSEventMaskLeftMouseUp | NSEventMaskKeyDown
                                                      handler:^NSEvent*(NSEvent* event) {
    return handleAppEvent(event);
  }];
  SetExtState(ns, "native_split_ready", "1", false);
  return 1;
}
