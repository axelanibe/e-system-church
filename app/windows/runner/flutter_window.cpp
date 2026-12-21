#include "flutter_window.h"

#include <memory>
#include <optional>
#include <string>

#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>
#include <windows.h>
#include <commctrl.h>

#include "flutter/generated_plugin_registrant.h"

#include <desktop_multi_window/desktop_multi_window_plugin.h>
#include <screen_retriever_windows/screen_retriever_windows_plugin_c_api.h>
#include <window_manager/window_manager_plugin.h>

namespace {

// Fenêtre fille projection. Elle ne doit jamais prendre le focus,
// ni afficher le curseur système. WS_EX_NOACTIVATE empêche
// l'activation par clic et par affichage. Le curseur est masqué
// côté Flutter par MouseRegion SystemMouseCursors.none.
// Aucun confinement global du curseur, régie inchangée.
HWND g_sortie_hwnd = nullptr;
HWND g_sortie_vue_hwnd = nullptr;
constexpr UINT_PTR kSortieSubclassId = 0xE57C;

LRESULT CALLBACK SortieSubclassProc(HWND hwnd, UINT message, WPARAM wparam,
                                    LPARAM lparam, UINT_PTR, DWORD_PTR) {
  if (message == WM_SETCURSOR) {
    SetCursor(nullptr);
    return TRUE;
  }
  if (message == WM_NCDESTROY) {
    RemoveWindowSubclass(hwnd, SortieSubclassProc, kSortieSubclassId);
    if (hwnd == g_sortie_hwnd) g_sortie_hwnd = nullptr;
    if (hwnd == g_sortie_vue_hwnd) g_sortie_vue_hwnd = nullptr;
  }
  return DefSubclassProc(hwnd, message, wparam, lparam);
}

void MasquerCurseurSiSurSortie() {
  POINT point{};
  if (!GetCursorPos(&point)) return;
  HWND cible = WindowFromPoint(point);
  if (cible == g_sortie_hwnd || cible == g_sortie_vue_hwnd ||
      (g_sortie_hwnd != nullptr && IsChild(g_sortie_hwnd, cible))) {
    SetCursor(nullptr);
  }
}
std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>>
    g_sortie_channel;

bool ReaffirmerSortieNonActivable(bool afficher) {
  if (g_sortie_hwnd == nullptr || !IsWindow(g_sortie_hwnd)) {
    return false;
  }
  LONG_PTR ex_style = GetWindowLongPtr(g_sortie_hwnd, GWL_EXSTYLE);
  ex_style |= WS_EX_NOACTIVATE | WS_EX_TOOLWINDOW;
  ex_style &= ~WS_EX_APPWINDOW;
  SetWindowLongPtr(g_sortie_hwnd, GWL_EXSTYLE, ex_style);
  SetWindowPos(g_sortie_hwnd, nullptr, 0, 0, 0, 0,
               SWP_NOACTIVATE | SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER |
                   SWP_FRAMECHANGED);
  if (afficher) {
    ShowWindow(g_sortie_hwnd, SW_SHOWNOACTIVATE);
  }
  MasquerCurseurSiSurSortie();
  return true;
}

}  // namespace

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  RECT frame = GetClientArea();

  // The size here must match the window dimensions to avoid unnecessary surface
  // creation / destruction in the startup path.
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  // Ensure that basic setup of the controller was successful.
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());
  // Fenêtre fille projection, moteur séparé. Sans cet enregistrement,
  // window_manager est absent dans la fille, son démarrage échoue avant
  // le premier rendu et la sortie reste cachée, aucune image.
  DesktopMultiWindowSetWindowCreatedCallback([](void* controller) {
    auto* flutter_view_controller =
        reinterpret_cast<flutter::FlutterViewController*>(controller);
    auto* registry = flutter_view_controller->engine();
    WindowManagerPluginRegisterWithRegistrar(
        registry->GetRegistrarForPlugin("WindowManagerPlugin"));
    ScreenRetrieverWindowsPluginCApiRegisterWithRegistrar(
        registry->GetRegistrarForPlugin("ScreenRetrieverWindowsPluginCApi"));

    HWND view_hwnd = flutter_view_controller->view()->GetNativeWindow();
    g_sortie_vue_hwnd = view_hwnd;
    g_sortie_hwnd = GetAncestor(view_hwnd, GA_ROOT);
    SetWindowSubclass(g_sortie_hwnd, SortieSubclassProc, kSortieSubclassId, 0);
    SetWindowSubclass(view_hwnd, SortieSubclassProc, kSortieSubclassId, 0);
    ReaffirmerSortieNonActivable(false);

    // Réaffirmation après plein écran, DPI, transition et contenu.
    // Dart appelle ce canal à chaque diapo reçue, renvoi périodique
    // compris. Aucun appel ne masque le curseur de la régie.
    g_sortie_channel =
        std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
            registry->messenger(), "ci.esystemchurch/sortie_curseur",
            &flutter::StandardMethodCodec::GetInstance());
    g_sortie_channel->SetMethodCallHandler(
        [](const flutter::MethodCall<flutter::EncodableValue>& call,
           std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
               result) {
          if (call.method_name() == "reaffirmer") {
            result->Success(flutter::EncodableValue(
                ReaffirmerSortieNonActivable(false)));
          } else if (call.method_name() == "afficher") {
            result->Success(flutter::EncodableValue(
                ReaffirmerSortieNonActivable(true)));
          } else {
            result->NotImplemented();
          }
        });
  });
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    this->Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::OnDestroy() {
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  switch (message) {
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
