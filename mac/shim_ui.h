// Bloodspace's own windows, menu and alerts. The plain C functions are called by the Blood core from
// its own thread or by the host in app/main.m. What is inside `__OBJC__` runs on the main thread only.
#pragma once
#include "shim.h"

// Text comes as UTF-8 bytes with a length. These return at once and do their work on the main thread.
void bs_ui_set_tray(const uint8_t *json, size_t len);
// An empty body closes the window.
void bs_ui_show_message(const uint8_t *title, size_t title_len, const uint8_t *body, size_t body_len,
                        bool has_warnings);
void bs_ui_show_secure_input(bool on);
void bs_ui_show_volume(double level, bool muted);
void bs_ui_set_start_at_login(bool on);
void bs_ui_open_in_editor(const uint8_t *path, size_t len);

// Waits for the answer. False if the app is asked to quit meanwhile.
bool bs_ui_ask_to_restore(void);

// Every argument, the program first, each followed by a NUL. Returns the size of all of them and
// copies at most `cap` bytes.
size_t bs_app_args(uint8_t *out, size_t cap);
// Shows the menu bar item, then waits until the user grants the permission. False if the app is asked
// to quit meanwhile.
bool bs_app_wait_for_accessibility(void);
// Keeps a file that the host writes if the core traps. A new call replaces the last one.
void bs_app_write_file_on_crash(const uint8_t *path, size_t path_len, const uint8_t *text, size_t text_len);
// Whether another process with this bundle id runs.
bool bs_app_is_running(const uint8_t *bundle_id, size_t len);
// Shows why the app can't start and waits until the user has read it. Does nothing if stderr is a
// terminal, because the text is there already.
void bs_app_show_error(const uint8_t *text, size_t len);

// For the host.
void bs_app_set_args(int argc, char *const *argv);
// Ends every wait of the core, now and later.
void bs_app_cancel_waits(void);
// Writes the file that the core left for a crash, if there is one.
void bs_app_save_crash_file(void);

#ifdef __OBJC__
#import <AppKit/AppKit.h>

#define BS_APP_NAME @"Bloodspace"
#define BS_APP_ID @"bloodspace"

// Runs a block on the main thread, also while a menu or an alert is open. The main dispatch queue
// would stop there, because it doesn't run blocks inside of a block.
void bs_ui_on_main(dispatch_block_t block);

// Saves the text of a crash and shows it.
void bs_app_report_crash(NSString *text);

// The property names are the JSON keys that mac/ui.blood writes.
@interface BSTrayItem : NSObject
@property BOOL is_mode;
@property(copy) NSString *name;
@property BOOL active;
@property BOOL has_fullscreen_windows;
@end

@interface BSTrayWorkspace : NSObject
@property(copy) NSString *name;
@property(copy) NSString *suffix;
@property BOOL focused;
@property BOOL visible;
@property BOOL effectively_empty;
@property BOOL has_fullscreen_windows;
@end

typedef NS_ENUM(NSInteger, BSPermission) { BSPermissionWaiting, BSPermissionGranted };

// Everything the menu bar item and its menu show.
@interface BSModel : NSObject
@property(copy) NSString *text;
@property(copy) NSArray<BSTrayItem *> *items;
@property BOOL enabled;
@property(copy) NSArray<BSTrayWorkspace *> *workspaces;
@property BOOL config_has_warnings;
@property BSPermission permission;
@property BOOL accessibility_lost;
// Returns NO and changes nothing if the JSON is broken.
- (BOOL)updateFromJSON:(NSData *)json;
@end

// The raw values are what upstream stores in the user defaults.
typedef NSString *BSStyle NS_TYPED_ENUM;
extern BSStyle const BSStyleMonospacedText, BSStyleSystemText, BSStyleSquares, BSStyleI3, BSStyleI3Ordered;
NSArray<BSStyle> *bs_ui_styles(void);
BSStyle bs_ui_current_style(void);

// The picture of the menu bar item, or nil if there is nothing to draw.
NSImage *bs_ui_label(BSModel *model, BSStyle style);
// The system symbol for an item, or nil if its name has none.
NSString *bs_ui_symbol_name(BSTrayItem *item);

BSModel *bs_ui_model(void);
void bs_ui_fill_menu(NSMenu *menu, BSModel *model);
NSMenu *bs_ui_main_menu(void);
void bs_ui_show_status_item(void);
void bs_ui_set_permission(BSPermission permission);
void bs_ui_post_menu(int32_t action, bool warnings_as_errors, NSString *workspace);

NSURL *bs_ui_editor_for(NSURL *file);
// The editor for config files in general, for the menu.
NSURL *bs_ui_config_editor(void);
// Asks the waiting core to show the permission prompt again.
void bs_app_request_permission_prompt(void);
void bs_app_restart(void);

// Creates or updates the message window without showing it.
NSWindow *bs_ui_message_window(NSString *title, NSString *body, BOOL has_warnings);
void bs_ui_message_window_update_buttons(void);
NSView *bs_ui_volume_view(double level);
NSString *bs_ui_volume_symbol(double level);
NSView *bs_ui_secure_input_view(void);
// The value of IOConsoleUsers in the I/O registry gives the process that holds secure input, or 0.
pid_t bs_ui_secure_input_owner(NSArray *sessions);
#endif
