// Screens, apps and the mouse, the start of everything, and the reads and writes that Blood calls.
#include "shim_ax.h"
#import <AppKit/AppKit.h>
#import <Security/AuthSession.h>
#include <math.h>

BS_LINK(AppKit);
BS_LINK(ApplicationServices);
BS_LINK(Security);

static NSString *const lock_screen = @"com.apple.loginwindow";

static NSRunningApplication *app_of(int32_t pid) {
  return [NSRunningApplication runningApplicationWithProcessIdentifier:pid];
}

bool bs_is_lock_screen(int32_t pid) { return [app_of(pid).bundleIdentifier isEqual:lock_screen]; }

// ---- Screens: the main thread publishes a copy, and nobody waits for the main thread. ----

static bs_screen *screens;  // with the lock
static uint32_t screen_count;
static atomic_bool separate_spaces;

// AppKit's y grows upwards from the bottom of the main screen.
static bs_rect flipped(NSRect r, double main_height) {
  return (bs_rect){r.origin.x, main_height - NSMaxY(r), r.size.width, r.size.height};
}

// NSScreen.mainScreen is the focused screen. The main one has the menu bar and the origin.
static NSScreen *main_screen(NSArray<NSScreen *> *all) {
  for (NSScreen *s in all) {
    if (NSEqualPoints(s.frame.origin, NSZeroPoint)) return s;
  }
  return all.firstObject;
}

static bool same_screens(const bs_screen *other, uint32_t count) {
  bs_buf a = {0}, b = {0};
  bs_put_screens(&a, screens, screen_count);
  bs_put_screens(&b, other, count);
  bool same = a.len == b.len && !memcmp(a.data, b.data, a.len);
  bs_buf_free(&a);
  bs_buf_free(&b);
  return same;
}

static void free_screens(bs_screen *all, uint32_t count) {
  for (uint32_t i = 0; i < count; i++) free((char *)all[i].name);
  free(all);
}

void bs_screens_publish(void) {
  atomic_store(&separate_spaces, NSScreen.screensHaveSeparateSpaces);
  NSArray<NSScreen *> *all = NSScreen.screens;
  if (all.count == 0) return;  // while displays are being reconfigured; keep the last ones
  NSScreen *main = main_screen(all);
  double height = main.frame.size.height;
  bs_screen *now = calloc(all.count, sizeof *now);
  if (!now) abort();
  uint32_t n = 0;
  for (NSScreen *s in all) {
    now[n++] = (bs_screen){
      .name = strdup(s.localizedName.UTF8String ?: ""), .rect = flipped(s.frame, height),
      .visible = flipped(s.visibleFrame, height), .is_main = s == main,
    };
  }
  bs_lock();
  bool first = screen_count == 0;
  bool same = same_screens(now, n);
  if (!same) {
    free_screens(screens, screen_count);
    screens = now;
    screen_count = n;
  }
  bs_unlock();
  if (same) free_screens(now, n);
  else if (!first) bs_post(BS_SCREENS_CHANGED, 0, 0, NULL);
}

// Also asks the main thread to look again, because not every change of the Dock is announced.
int64_t bs_screens(void) {
  static atomic_bool asked;
  if (!atomic_exchange(&asked, true)) {
    dispatch_async(dispatch_get_main_queue(), ^{
      atomic_store(&asked, false);
      bs_screens_publish();
    });
  }
  bs_buf out = {0};
  bs_lock();
  bs_put_screens(&out, screens, screen_count);
  bs_unlock();
  return bs_give(&out);
}

bool bs_separate_spaces(void) { return atomic_load(&separate_spaces); }

static double distance_squared(bs_rect r, double x, double y) {
  double dx = fmax(fmax(r.x - x, 0), x - (r.x + r.width - 1));
  double dy = fmax(fmax(r.y - y, 0), y - (r.y + r.height - 1));
  return dx * dx + dy * dy;
}

bs_rect bs_visible_rect_near(double x, double y) {
  bs_rect best = {0, 0, 1920, 1080};
  double least = INFINITY;
  bs_lock();
  for (uint32_t i = 0; i < screen_count; i++) {
    double d = distance_squared(screens[i].rect, x, y);
    if (d >= least) continue;
    least = d;
    best = screens[i].visible;
  }
  bs_unlock();
  return best;
}

// ---- Apps ----

int64_t bs_running_apps(void) {
  @autoreleasepool {
    bs_buf apps = {0}, out = {0};
    uint32_t count = 0;
    for (NSRunningApplication *a in NSWorkspace.sharedWorkspace.runningApplications) {
      if (a.processIdentifier == getpid() || [a.bundleIdentifier isEqual:lock_screen]) continue;
      bs_running_app app = {
        .pid = a.processIdentifier, .policy = (uint8_t)a.activationPolicy, .hidden = a.hidden,
        .bundle_id = a.bundleIdentifier.UTF8String, .name = a.localizedName.UTF8String,
        .exec_path = a.executableURL.path.UTF8String, .bundle_path = a.bundleURL.path.UTF8String,
      };
      bs_put_app(&apps, &app);
      count++;
    }
    bs_put_u32(&out, count);
    bs_put_bytes(&out, apps.data, apps.len);
    bs_buf_free(&apps);
    return bs_give(&out);
  }
}

int32_t bs_frontmost_pid(void) {
  @autoreleasepool {
    NSRunningApplication *app = NSWorkspace.sharedWorkspace.frontmostApplication;
    return app ? app.processIdentifier : -1;
  }
}

bool bs_screen_is_locked(void) {
  @autoreleasepool {
    return [NSWorkspace.sharedWorkspace.frontmostApplication.bundleIdentifier isEqual:lock_screen];
  }
}

void bs_focus_app(int32_t pid) {
  bs_jobs_cancel_focus();
  @autoreleasepool {
    [app_of(pid) activateWithOptions:0];
  }
}

void bs_unhide_app(int32_t pid) {
  @autoreleasepool {
    [app_of(pid) unhide];
  }
}

bool bs_terminate_app(int32_t pid) {
  @autoreleasepool {
    return [app_of(pid) terminate];
  }
}

// ---- Windows ----

// The window server answers this, not the app. As in AeroSpace, one look per window is enough.
static NSNumber *level_of(uint32_t window) {
  static NSDictionary<NSNumber *, NSNumber *> *levels;
  @synchronized(lock_screen) {
    if (levels[@(window)]) return levels[@(window)];
    NSMutableDictionary *now = [NSMutableDictionary new];
    CFArrayRef raw = CGWindowListCopyWindowInfo(kCGWindowListExcludeDesktopElements | kCGWindowListOptionAll, kCGNullWindowID);
    for (NSDictionary *w in (NSArray *)CFBridgingRelease(raw)) {
      NSNumber *number = w[(id)kCGWindowNumber], *layer = w[(id)kCGWindowLayer];
      if (number && layer) now[number] = layer;
    }
    levels = now;
    return levels[@(window)];
  }
}

static void answer_level(const bs_request *r, bs_buf *reply) {
  NSNumber *level = level_of(r->id);
  if (level) bs_reply_u64(reply, BS_REPLY_LEVEL, (uint64_t)level.longLongValue);
  else bs_put_u8(reply, BS_REPLY_ABSENT);
}

int64_t bs_ax_read(const uint8_t *wire, size_t len, int32_t mode) {
  size_t count = len / BS_REQUEST_SIZE;
  bs_request *requests = calloc(count + 1, sizeof *requests);
  bs_buf *replies = calloc(count + 1, sizeof *replies);
  if (!requests || !replies) abort();
  uint32_t timeout_ms = mode == BS_MODE_STARTUP ? 10000 : 1000;
  @autoreleasepool {
    for (size_t i = 0; i < count; i++) {
      bs_request *r = &requests[i];
      bool known = bs_decode_request(wire + i * BS_REQUEST_SIZE, r);
      if (!known || r->pid <= 0) bs_put_u8(&replies[i], BS_REPLY_ABSENT);
      else if (r->kind == BS_READ_LEVEL) answer_level(r, &replies[i]);
      // Hundreds of questions, and somebody waits for the answer.
      else if (r->kind == BS_READ_DUMP_WINDOW || r->kind == BS_READ_DUMP_APP) timeout_ms = 10000;
    }
  }
  bool done = bs_jobs_read(requests, replies, count, mode == BS_MODE_CANCELLABLE, timeout_ms);
  bs_buf out = {0};
  for (size_t i = 0; i < count; i++) {
    bs_put_bytes(&out, replies[i].data, replies[i].len);
    bs_buf_free(&replies[i]);
  }
  free(requests);
  free(replies);
  if (done) return bs_give(&out);
  bs_buf_free(&out);
  return -1;
}

int32_t bs_window_is_at(double x, double y) {
  bs_request r = {.kind = BS_READ_WINDOW_AT, .x = x, .y = y};
  bs_buf reply = {0};
  bool done = bs_jobs_read(&r, &reply, 1, true, 1000);
  int32_t answer = -1;
  if (done && reply.data[0] == BS_REPLY_COUNT) answer = reply.data[1];
  bs_buf_free(&reply);
  return answer;
}

void bs_ax_write(int32_t kind, int32_t pid, uint32_t window, bool on) {
  bs_write w = {.kind = kind, .pid = pid, .id = window, .on = on};
  bs_jobs_write(&w, 0);
}

void bs_ax_set_frame(int32_t pid, uint32_t window, bool has_position, double x, double y, bool has_size,
                     double width, double height, bool wait) {
  bs_write w = {
    .kind = BS_WRITE_FRAME, .pid = pid, .id = window, .has_position = has_position, .has_size = has_size,
    .frame = {x, y, width, height},
  };
  // Each question to a hung app takes a second. Quitting must not wait for all of them.
  bs_jobs_write(&w, wait ? 3000 : 0);
}

void bs_ax_restore_all(uint32_t timeout_ms) { bs_jobs_restore_all(timeout_ms); }

// ---- The mouse ----

void bs_mouse(double *xy, size_t count) {
  if (count < 2) return;
  CGEventRef event = CGEventCreate(NULL);
  CGPoint p = event ? CGEventGetLocation(event) : CGPointZero;
  if (event) CFRelease(event);
  xy[0] = p.x;
  xy[1] = p.y;
}

bool bs_left_mouse_down(void) { return NSEvent.pressedMouseButtons == 1; }

void bs_move_mouse(double x, double y) {
  CGEventRef event = CGEventCreateMouseEvent(NULL, kCGEventMouseMoved, CGPointMake(x, y), kCGMouseButtonLeft);
  if (!event) return;
  CGEventPost(kCGHIDEventTap, event);
  CFRelease(event);
}

void bs_watch_mouse(bool on) {
  dispatch_async(dispatch_get_main_queue(), ^{
    static id monitor;
    if (on == (monitor != nil)) return;
    if (on) {
      monitor = [NSEvent addGlobalMonitorForEventsMatchingMask:NSEventMaskMouseMoved handler:^(NSEvent *e) {
        (void)e;
        bs_post(BS_MOUSE_MOVED, 0, 0, NULL);
      }];
    } else {
      [NSEvent removeMonitor:monitor];
      monitor = nil;
    }
  });
}

int64_t bs_login_session(void) {
  SecuritySessionId id = 0;
  SessionAttributeBits attributes = 0;
  return SessionGetInfo(callerSecuritySession, &id, &attributes) == errSecSuccess ? id : -1;
}

int64_t bs_composed(const uint8_t *text, size_t len) {
  @autoreleasepool {
    NSString *s = [[NSString alloc] initWithBytes:len ? text : (const uint8_t *)"" length:len encoding:NSUTF8StringEncoding];
    NSData *d = [s.precomposedStringWithCanonicalMapping dataUsingEncoding:NSUTF8StringEncoding];
    bs_buf out = {0};
    bs_put_bytes(&out, d.bytes, d.length);
    return bs_give(&out);
  }
}

static int64_t give_str(NSString *s) {
  bs_buf out = {0};
  bs_put_bytes(&out, s.UTF8String, strlen(s.UTF8String));
  return bs_give(&out);
}

int64_t bs_os_version(void) {
  @autoreleasepool {
    return give_str(NSProcessInfo.processInfo.operatingSystemVersionString);
  }
}

static const char *bundle_text(NSBundle *bundle, CFStringRef key) {
  id value = [bundle objectForInfoDictionaryKey:(__bridge NSString *)key];
  return [value isKindOfClass:NSString.class] ? [value UTF8String] : NULL;
}

int64_t bs_app_version(int32_t pid) {
  @autoreleasepool {
    NSURL *url = app_of(pid).bundleURL;
    NSBundle *bundle = url ? [NSBundle bundleWithURL:url] : nil;
    bs_buf out = {0};
    bs_put_optional_str(&out, bundle_text(bundle, CFSTR("CFBundleShortVersionString")));
    bs_put_optional_str(&out, bundle_text(bundle, kCFBundleVersionKey));
    return bs_give(&out);
  }
}

// ---- Start ----

static void on_workspace(NSNotification *n) {
  NSRunningApplication *app = n.userInfo[NSWorkspaceApplicationKey];
  if ([n.name isEqual:NSWorkspaceDidTerminateApplicationNotification] && app) bs_jobs_forget(app.processIdentifier);
  if ([app.bundleIdentifier isEqual:lock_screen]) return;
  if ([n.name isEqual:NSWorkspaceDidActivateApplicationNotification]) bs_post(BS_APP_ACTIVATED, 0, 0, NULL);
  else if ([n.name isEqual:NSWorkspaceDidHideApplicationNotification]) bs_post(BS_APP_HIDDEN, 0, 0, NULL);
  else bs_post(BS_NOTIFICATION, 0, 0, n.name.UTF8String);
}

static void watch_workspace(void) {
  NSArray<NSNotificationName> *names = @[
    NSWorkspaceDidLaunchApplicationNotification, NSWorkspaceDidActivateApplicationNotification,
    NSWorkspaceDidHideApplicationNotification, NSWorkspaceDidUnhideApplicationNotification,
    NSWorkspaceActiveSpaceDidChangeNotification, NSWorkspaceDidTerminateApplicationNotification
  ];
  NSOperationQueue *main = NSOperationQueue.mainQueue;
  for (NSNotificationName name in names) {
    [NSWorkspace.sharedWorkspace.notificationCenter addObserverForName:name object:nil queue:main
                                                            usingBlock:^(NSNotification *n) { on_workspace(n); }];
  }
  [NSNotificationCenter.defaultCenter addObserverForName:NSApplicationDidChangeScreenParametersNotification
                                                  object:nil queue:main
                                              usingBlock:^(NSNotification *n) {
                                                (void)n;
                                                bs_screens_publish();
                                              }];
}

static void start(void) {
  bs_ax_set_timeout();
  bs_screens_publish();
  watch_workspace();
  [NSEvent addGlobalMonitorForEventsMatchingMask:NSEventMaskLeftMouseUp handler:^(NSEvent *e) {
    (void)e;
    bs_post(BS_LEFT_MOUSE_UP, 0, 0, NULL);
  }];
  bs_hotkeys_start();
  bs_jobs_start(&bs_ax_backend);
}

void bs_ax_start(void) {
  if (NSThread.isMainThread) {
    start();
    return;
  }
  dispatch_semaphore_t done = dispatch_semaphore_create(0);
  // Not the main queue: it stands still while one of its own blocks shows an alert.
  CFRunLoopPerformBlock(CFRunLoopGetMain(), kCFRunLoopCommonModes, ^{
    start();
    dispatch_semaphore_signal(done);
  });
  CFRunLoopWakeUp(CFRunLoopGetMain());
  dispatch_semaphore_wait(done, DISPATCH_TIME_FOREVER);
}
