// Private to shim_ax_*.m and its C tests. shim.h is what other files may use.
#pragma once
#include "shim.h"
#include <stdatomic.h>

// ---- Bytes sent to Blood. mac/codec.blood is the other side; mac/test/golden.txt pins both. ----

typedef struct { uint8_t *data; size_t len, cap; } bs_buf;
void bs_buf_free(bs_buf *b);
void bs_put_bytes(bs_buf *b, const void *data, size_t len);
void bs_put_u8(bs_buf *b, uint8_t v);
void bs_put_u32(bs_buf *b, uint32_t v);
void bs_put_u64(bs_buf *b, uint64_t v);
void bs_put_f64(bs_buf *b, double v);
// A u32 length, then the bytes. NULL is written as "".
void bs_put_str(bs_buf *b, const char *utf8);
// A flag, and the text unless it is NULL.
void bs_put_optional_str(bs_buf *b, const char *utf8);

// Bounds-checked reading. After a failure `ok` is false and every value is 0 or NULL.
typedef struct { const uint8_t *data; size_t left; bool ok; } bs_reader;
uint8_t bs_get_u8(bs_reader *r);
uint32_t bs_get_u32(bs_reader *r);
// NUL-terminated copy for free(). A string with a NUL inside is a failure.
char *bs_get_str(bs_reader *r);

// Keeps `b` for this thread's next bs_take and returns its length.
int64_t bs_give(bs_buf *b);
// Copies what the last call on this thread produced.
void bs_take(uint8_t *out, size_t cap);

// The cases of `wm.AxRequest`, in order, then one of our own.
enum {
  BS_READ_WINDOWS, BS_READ_FOCUSED, BS_READ_COUNT, BS_READ_FRAME, BS_READ_TITLE, BS_READ_STATE,
  BS_READ_SNAPSHOT, BS_READ_LEVEL, BS_READ_DUMP_WINDOW, BS_READ_DUMP_APP,
  BS_READ_KINDS,
  BS_READ_WINDOW_AT = BS_READ_KINDS  // is there a window at x, y? Answers with a Count of 0 or 1.
};
// On the wire: kind u8, keep_missing u8, 0 u16, pid i32, id u32.
enum { BS_REQUEST_SIZE = 12 };
typedef struct {
  uint8_t kind;
  bool keep_missing;
  int32_t pid;
  uint32_t id;
  double x, y;
} bs_request;
bool bs_decode_request(const uint8_t *wire, bs_request *out);

// The cases of `wm.AxReply`, in order.
enum {
  BS_REPLY_TIMEOUT, BS_REPLY_ABSENT, BS_REPLY_WINDOWS, BS_REPLY_FOCUSED, BS_REPLY_COUNT,
  BS_REPLY_FRAME, BS_REPLY_TITLE, BS_REPLY_STATE, BS_REPLY_SNAPSHOT, BS_REPLY_LEVEL, BS_REPLY_DUMP
};
// The cases of `wm.Attr`, in order.
typedef enum { BS_PRESENT, BS_ABSENT, BS_TIMEOUT } bs_presence;
typedef struct { bs_presence is; bool value; } bs_attr_bool;
typedef struct { bs_presence is; const char *value; } bs_attr_str;
typedef struct { bs_presence is; bs_attr_bool enabled; } bs_attr_button;
typedef struct {
  bs_attr_str subrole, title, identifier;
  bs_attr_button close, fullscreen, zoom, minimize;
  bs_attr_bool is_focused, is_main, is_focused_window_of_app;
} bs_snapshot;
typedef struct {
  uint32_t id;
  bool listed, close, fullscreen, minimize;
  const char *subrole;
} bs_found_window;
typedef struct { double x, y, width, height; } bs_rect;

void bs_reply_windows(bs_buf *b, const bs_found_window *windows, uint32_t count);
void bs_reply_u32(bs_buf *b, uint8_t kind, uint32_t v);
void bs_reply_u64(bs_buf *b, uint8_t kind, uint64_t v);
void bs_reply_frame(bs_buf *b, bs_rect frame);
void bs_reply_str(bs_buf *b, uint8_t kind, const char *utf8);
void bs_reply_state(bs_buf *b, uint8_t state);
void bs_reply_snapshot(bs_buf *b, const bs_snapshot *s);
void bs_put_event(bs_buf *b, int32_t kind, int64_t x, int64_t y, const char *text, size_t len);

typedef struct { const char *name; bs_rect rect, visible; bool is_main; } bs_screen;
void bs_put_screens(bs_buf *b, const bs_screen *screens, uint32_t count);
typedef struct {
  int32_t pid;
  uint8_t policy;  // the cases of `wm.ActivationPolicy`, in order
  bool hidden;
  const char *bundle_id, *name, *exec_path, *bundle_path;  // NULL if unknown
} bs_running_app;
void bs_put_app(bs_buf *b, const bs_running_app *app);

// ---- The event queue ----

// One lock and one condition guard the queue, the jobs and the hotkey list.
void bs_lock(void);
void bs_unlock(void);
void bs_wake(void);  // wakes every waiter
uint64_t bs_now_ns(void);
// Waits for bs_wake with the lock held. False once `deadline_ns` has passed.
bool bs_wait_until(uint64_t deadline_ns);
#define BS_FOREVER UINT64_MAX

// Like bs_post, for text with a length.
void bs_post_bytes(int32_t kind, int64_t a, int64_t b, const uint8_t *text, size_t len);
// Waits at most `timeout_ms`, or for ever if it is negative. Gives the event, or -1 if none came.
int64_t bs_next(int64_t timeout_ms);
// A Quit, Request, KeyPressed or Menu event waits. Call with the lock held.
bool bs_urgent_waits(void);

typedef struct { uint16_t code; uint8_t mods; } bs_key;  // mods: command 1, option 2, control 4, shift 8
// Makes `keys` the current hotkeys. A press that still waits in the queue follows its key to the new
// index, and is dropped if the key isn't among them: the binding of the mode at that time counts.
void bs_keys_replace(const bs_key *keys, size_t count);
size_t bs_keys_copy(bs_key **out);  // for free()
void bs_key_pressed(bs_key key);

// ---- Jobs: one thread with a run loop per app ----

typedef struct bs_job bs_job;
enum {
  BS_WRITE_FRAME, BS_WRITE_FULLSCREEN, BS_WRITE_MINIMIZED,  // these share one slot per window
  BS_WRITE_CLOSE,                                           // cancels the slot
  BS_WRITE_FOCUS,                                           // one slot for all apps
  BS_WRITE_RESTORE                                          // all windows of the app
};
typedef struct {
  int32_t kind, pid;
  uint32_t id;
  bool on, has_position, has_size;
  bs_rect frame;
} bs_write;

// What the app threads do. The C tests put a fake one here.
typedef struct {
  // On the new app thread. NULL if the app can't be observed; it is tried again at the next read.
  void *(*open)(int32_t pid);
  void (*close)(void *app);
  // The process has ended. Any thread, lock held.
  bool (*gone)(int32_t pid);
  void (*read)(void *app, const bs_request *r, const bs_job *job, bs_buf *reply);
  void (*write)(void *app, const bs_write *w, const bs_job *job);
} bs_backend;
void bs_jobs_start(const bs_backend *backend);
// Long jobs ask this between steps and stop.
bool bs_job_cancelled(const bs_job *job);

// Asks all apps at once. An entry of `replies` that isn't empty is already answered. False if a
// `cancellable` read was given up. What isn't answered in time gets a timeout.
bool bs_jobs_read(const bs_request *requests, bs_buf *replies, size_t count, bool cancellable,
                  uint32_t timeout_ms);
// Ignored for an app that was never read. Waits for the end if `wait_ms` isn't 0.
void bs_jobs_write(const bs_write *w, uint32_t wait_ms);
void bs_jobs_cancel_focus(void);
void bs_jobs_restore_all(uint32_t timeout_ms);
void bs_jobs_forget(int32_t pid);
size_t bs_jobs_app_count(void);

// ---- The system ----

extern const bs_backend bs_ax_backend;
void bs_ax_set_timeout(void);
bool bs_is_lock_screen(int32_t pid);

void bs_screens_publish(void);  // main thread
bs_rect bs_visible_rect_near(double x, double y);

void bs_hotkeys_start(void);  // main thread

// ---- Called by mac/live.blood. An int64_t result is a length for bs_take. ----

// `wire` holds requests of BS_REQUEST_SIZE bytes. -1 if the read was cancelled.
// The cases of `wm.ReadMode`, in order.
enum { BS_MODE_CANCELLABLE, BS_MODE_UNINTERRUPTED, BS_MODE_STARTUP };
int64_t bs_ax_read(const uint8_t *wire, size_t len, int32_t mode);
void bs_ax_write(int32_t kind, int32_t pid, uint32_t window, bool on);
void bs_ax_set_frame(int32_t pid, uint32_t window, bool has_position, double x, double y, bool has_size,
                     double width, double height, bool wait);
// 1 or 0, or -1 if macOS doesn't say. Gives up when a command waits.
int32_t bs_window_is_at(double x, double y);

int64_t bs_screens(void);
bool bs_separate_spaces(void);
int64_t bs_running_apps(void);
int32_t bs_frontmost_pid(void);  // -1 if there is none
bool bs_screen_is_locked(void);
// Doesn't ask the app anything, so it works even if the app hangs.
void bs_focus_app(int32_t pid);
void bs_unhide_app(int32_t pid);
bool bs_terminate_app(int32_t pid);

void bs_mouse(double *xy, size_t count);
bool bs_left_mouse_down(void);
void bs_move_mouse(double x, double y);
void bs_watch_mouse(bool on);
// `wire`: per key the code as u16, the modifiers of bs_key and a zero.
void bs_set_hotkeys(const uint8_t *wire, size_t len);
bool bs_secure_input(void);

// `wire`: the program, the arguments, and the environment as K=V. Gives the pid, or -errno.
int32_t bs_spawn(const uint8_t *wire, size_t len);
// `kind` is a case of `wm.AudioChange`, in order. `percent` is for the last one.
void bs_volume_change(int32_t kind, int32_t percent);
double bs_volume_level(void);  // 0 to 1, or -1 if the device has no volume
bool bs_volume_muted(void);
int64_t bs_os_version(void);
// Two optional strings: the short version and the build.
int64_t bs_app_version(int32_t pid);
// The UTF-8 text in Unicode's composed form (NFC).
int64_t bs_composed(const uint8_t *text, size_t len);
int64_t bs_login_session(void);  // -1 if macOS doesn't say
void bs_watch_file(const uint8_t *path, size_t len);  // empty: stop
