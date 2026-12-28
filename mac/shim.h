// Shared by the Objective-C files of this package. shim_ax.m owns the event queue and everything
// about other apps' windows; shim_ui.m owns Bloodspace's own windows, menu and alerts.
#pragma once
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

// Makes whatever links this object file also link the framework. package.blood says why.
#define BS_LINK(framework) __asm__(".linker_option \"-framework\", \"" #framework "\"")

// The cases of `wm.MacEvent`, in order.
enum {
  BS_QUIT, BS_REQUEST, BS_KEY_PRESSED, BS_MENU, BS_LEFT_MOUSE_UP, BS_MOUSE_MOVED,
  BS_WINDOW_MOVED, BS_WINDOW_RESIZED, BS_FILE_CHANGED, BS_SCREENS_CHANGED,
  BS_APP_ACTIVATED, BS_APP_HIDDEN, BS_NOTIFICATION
};
// The cases of `wm.MenuAction`, in order. For BS_MENU: `a` is one of these, `b` is
// `warnings_as_errors` and `text` is the workspace.
enum { BS_MENU_FOCUS_WORKSPACE, BS_MENU_TOGGLE_ENABLED, BS_MENU_RELOAD_CONFIG, BS_MENU_OPEN_CONFIG };

// Queues an event. Callable from any thread. `text` is copied and may be NULL. For window events
// `a` is the pid and `b` the window id; for BS_KEY_PRESSED `a` is the index.
void bs_post(int32_t kind, int64_t a, int64_t b, const char *text);

// Starts everything that shim_ax*.m watches: accessibility, screens, apps, the mouse, SIGTERM and
// SIGINT. The host calls it once on the main thread, after `[NSApplication sharedApplication]` and
// the accessibility permission, and before the Blood core starts.
void bs_ax_start(void);

// Called by shim_ax_app.m when macOS refuses the accessibility API although the permission is granted;
// shim_ui.m then offers "Restart" in the menu.
void bs_ui_accessibility_lost(void);

// Puts every window back on screen from the shim's own records, without the Blood core. The host
// calls it after a trap. Waits at most `timeout_ms`.
void bs_ax_restore_all(uint32_t timeout_ms);
