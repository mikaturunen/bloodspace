// The accessibility calls: what an app thread does for its app. Only this file asks other apps.
#include "shim_ax.h"
#import <AppKit/AppKit.h>
#include <errno.h>
#include <signal.h>

BS_LINK(AppKit);
BS_LINK(ApplicationServices);

// Private, but there is no public way from an element to its window id. AeroSpace uses it too.
AXError _AXUIElementGetWindow(AXUIElementRef element, uint32_t *id);

static NSString *const enhanced_ui = @"AXEnhancedUserInterface";
static NSString *const fullscreen = @"AXFullScreen";

@interface BSWindow : NSObject {
 @public
  uint32_t id;
  id ax;
  NSString *subrole;
  bool close, fullscreen_button, minimize;
  CGSize size;  // when it was found; what a restore goes back to
}
@end
@implementation BSWindow
@end

@interface BSApp : NSObject {
 @public
  int32_t pid;
  id ax;
  id observer;
  NSRunningApplication *app;
  NSMutableArray<BSWindow *> *windows;  // in the order they were found
}
@end
@implementation BSApp
@end

static AXUIElementRef element(id ax) { return (__bridge AXUIElementRef)ax; }

static bs_presence presence(AXError e) { return e == kAXErrorCannotComplete ? BS_TIMEOUT : BS_ABSENT; }

typedef struct { bs_presence is; id value; } attr;

static attr get_attr(id ax, NSString *name) {
  CFTypeRef raw = NULL;
  AXError e = AXUIElementCopyAttributeValue(element(ax), (__bridge CFStringRef)name, &raw);
  id value = CFBridgingRelease(raw);
  if (e != kAXErrorSuccess) return (attr){presence(e), nil};
  return value ? (attr){BS_PRESENT, value} : (attr){BS_ABSENT, nil};
}

static attr one_of_many(id value) {
  CFTypeRef raw = (__bridge CFTypeRef)value;
  if (CFGetTypeID(raw) == CFNullGetTypeID()) return (attr){BS_ABSENT, nil};
  if (CFGetTypeID(raw) == AXValueGetTypeID() && AXValueGetType(raw) == kAXValueTypeAXError) {
    AXError e = kAXErrorFailure;
    AXValueGetValue(raw, kAXValueTypeAXError, &e);
    return (attr){presence(e), nil};
  }
  return (attr){BS_PRESENT, value};
}

// One round trip for all `names`.
static void get_attrs(id ax, NSArray<NSString *> *names, AXCopyMultipleAttributeOptions options, attr *out) {
  CFArrayRef raw = NULL;
  AXError e = AXUIElementCopyMultipleAttributeValues(element(ax), (__bridge CFArrayRef)names, options, &raw);
  NSArray *values = CFBridgingRelease(raw);
  for (NSUInteger i = 0; i < names.count; i++) {
    if (e != kAXErrorSuccess) out[i] = (attr){presence(e), nil};
    else out[i] = i < values.count ? one_of_many(values[i]) : (attr){BS_ABSENT, nil};
  }
}

static void set_attr(id ax, NSString *name, id value) {
  AXUIElementSetAttributeValue(element(ax), (__bridge CFStringRef)name, (__bridge CFTypeRef)value);
}

static bool is_element(id value) {
  return value && CFGetTypeID((__bridge CFTypeRef)value) == AXUIElementGetTypeID();
}
static NSString *as_text(attr a) { return [a.value isKindOfClass:NSString.class] ? a.value : nil; }

static bs_attr_bool as_bool(attr a) {
  if (a.is != BS_PRESENT) return (bs_attr_bool){a.is, false};
  if (![a.value isKindOfClass:NSNumber.class]) return (bs_attr_bool){BS_ABSENT, false};
  return (bs_attr_bool){BS_PRESENT, [a.value boolValue]};
}

static bool as_struct(attr a, AXValueType type, void *out) {
  if (a.is != BS_PRESENT || CFGetTypeID((__bridge CFTypeRef)a.value) != AXValueGetTypeID()) return false;
  return AXValueGetValue((__bridge AXValueRef)a.value, type, out);
}

// Lossy, because an app can send half a surrogate pair.
static NSString *clean(NSString *s) {
  NSData *d = [s dataUsingEncoding:NSUTF8StringEncoding allowLossyConversion:YES];
  return [[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding] ?: @"";
}

static bs_attr_str as_str(attr a) {
  if (a.is != BS_PRESENT) return (bs_attr_str){a.is, NULL};
  NSString *s = as_text(a);
  return s ? (bs_attr_str){BS_PRESENT, clean(s).UTF8String} : (bs_attr_str){BS_ABSENT, NULL};
}

typedef struct { bs_presence is; uint32_t id; } window_id;

static window_id window_of(AXUIElementRef ax) {
  uint32_t id = 0;
  AXError e = _AXUIElementGetWindow(ax, &id);
  if (e != kAXErrorSuccess) return (window_id){presence(e), 0};
  return id != kCGNullWindowID ? (window_id){BS_PRESENT, id} : (window_id){BS_ABSENT, 0};
}

// ---- Notifications ----

static void on_notification(AXObserverRef observer, AXUIElementRef ax, CFStringRef name, void *info) {
  (void)observer;
  bool moved = CFEqual(name, kAXMovedNotification);
  if (moved || CFEqual(name, kAXResizedNotification)) {
    window_id w = window_of(ax);
    if (w.is == BS_PRESENT) {
      bs_post(moved ? BS_WINDOW_MOVED : BS_WINDOW_RESIZED, (int64_t)(intptr_t)info, w.id, NULL);
      return;
    }
  }
  bs_post(BS_NOTIFICATION, 0, 0, ((__bridge NSString *)name).UTF8String);
}

static void unsubscribe(BSApp *app, id ax, NSArray<NSString *> *names) {
  for (NSString *name in names) {
    AXObserverRemoveNotification((__bridge AXObserverRef)app->observer, element(ax), (__bridge CFStringRef)name);
  }
}

static AXError subscribe(BSApp *app, id ax, NSArray<NSString *> *names) {
  for (NSString *name in names) {
    AXError e = AXObserverAddNotification((__bridge AXObserverRef)app->observer, element(ax),
                                          (__bridge CFStringRef)name, (void *)(intptr_t)app->pid);
    if (e != kAXErrorSuccess && e != kAXErrorNotificationAlreadyRegistered) {
      unsubscribe(app, ax, names);
      return e;
    }
  }
  return kAXErrorSuccess;
}

static NSArray<NSString *> *window_notifications(void) {
  return @[
    (id)kAXUIElementDestroyedNotification, (id)kAXWindowDeminiaturizedNotification,
    (id)kAXWindowMiniaturizedNotification, (id)kAXMovedNotification, (id)kAXResizedNotification
  ];
}

// ---- The app and its windows ----

static void *open_app(int32_t pid) {
  if (pid == 0) return (void *)CFBridgingRetain([BSApp new]);  // for BS_READ_WINDOW_AT
  // Asking ourselves crashes, and the windows of the lock screen aren't real ones.
  if (pid == getpid() || bs_is_lock_screen(pid)) return NULL;
  BSApp *app = [BSApp new];
  app->pid = pid;
  app->app = [NSRunningApplication runningApplicationWithProcessIdentifier:pid];
  app->ax = CFBridgingRelease(AXUIElementCreateApplication(pid));
  app->windows = [NSMutableArray new];
  AXObserverRef observer = NULL;
  AXError e = AXObserverCreate(pid, on_notification, &observer);
  app->observer = CFBridgingRelease(observer);
  if (e == kAXErrorSuccess) {
    e = subscribe(app, app->ax, @[
      (id)kAXWindowCreatedNotification, (id)kAXFocusedWindowChangedNotification,
      (id)kAXMainWindowChangedNotification
    ]);
  }
  if (e != kAXErrorSuccess) {
    // AXIsProcessTrusted still says yes in this state, for example after the app was replaced on disk.
    if (e == kAXErrorAPIDisabled) bs_ui_accessibility_lost();
    return NULL;
  }
  CFRunLoopAddSource(CFRunLoopGetCurrent(), AXObserverGetRunLoopSource(observer), kCFRunLoopDefaultMode);
  return (void *)CFBridgingRetain(app);
}

static void close_app(void *state) {
  BSApp *app = CFBridgingRelease(state);
  if (!app->observer) return;
  CFRunLoopSourceRef source = AXObserverGetRunLoopSource((__bridge AXObserverRef)app->observer);
  CFRunLoopRemoveSource(CFRunLoopGetCurrent(), source, kCFRunLoopDefaultMode);
}

static bool app_gone(int32_t pid) { return pid != 0 && kill(pid, 0) != 0 && errno == ESRCH; }

static BSWindow *find_window(BSApp *app, uint32_t id) {
  for (BSWindow *w in app->windows) {
    if (w->id == id) return w;
  }
  return nil;
}

static BSWindow *find_or_add_window(BSApp *app, uint32_t number, id ax) {
  BSWindow *known = find_window(app, number);
  if (known) return known;
  // Some apps let you drag a tab out into a new window. Wait until it is dropped.
  if (NSEvent.pressedMouseButtons == 1) return nil;
  attr a[5];
  get_attrs(ax, @[
    (id)kAXSubroleAttribute, (id)kAXCloseButtonAttribute, (id)kAXFullScreenButtonAttribute,
    (id)kAXMinimizeButtonAttribute, (id)kAXSizeAttribute
  ], 0, a);
  for (int i = 0; i < 4; i++) {
    if (a[i].is == BS_TIMEOUT) return nil;
  }
  if (subscribe(app, ax, window_notifications()) != kAXErrorSuccess) return nil;
  BSWindow *w = [BSWindow new];
  w->id = number;
  w->ax = ax;
  w->subrole = clean(as_text(a[0]) ?: @"");
  w->close = a[1].is == BS_PRESENT;
  w->fullscreen_button = a[2].is == BS_PRESENT;
  w->minimize = a[3].is == BS_PRESENT;
  as_struct(a[4], kAXValueTypeCGSize, &w->size);
  [app->windows addObject:w];
  return w;
}

static void forget_window(BSApp *app, BSWindow *w) {
  unsubscribe(app, w->ax, window_notifications());
  [app->windows removeObject:w];
}

// ---- Reads ----

static void read_windows(BSApp *app, const bs_request *r, const bs_job *job, bs_buf *reply) {
  attr list = get_attr(app->ax, (id)kAXWindowsAttribute);
  if (list.is == BS_TIMEOUT) {
    bs_put_u8(reply, BS_REPLY_TIMEOUT);
    return;
  }
  if (!r->keep_missing) {
    for (BSWindow *w in app->windows.copy) {
      if (bs_job_cancelled(job)) return;
      if (window_of(element(w->ax)).is == BS_ABSENT) forget_window(app, w);
    }
  }
  NSMutableSet<NSNumber *> *listed = [NSMutableSet new];
  NSArray *elements = [list.value isKindOfClass:NSArray.class] ? list.value : @[];
  for (id ax in elements) {
    if (bs_job_cancelled(job)) return;
    // Finder's desktop is in the list too, but isn't a window.
    window_id w = is_element(ax) ? window_of(element(ax)) : (window_id){BS_ABSENT, 0};
    if (w.is != BS_PRESENT) continue;
    find_or_add_window(app, w.id, ax);
    [listed addObject:@(w.id)];
  }
  uint32_t count = (uint32_t)app->windows.count;
  bs_found_window *found = calloc(count + 1, sizeof *found);
  if (!found) abort();
  for (uint32_t i = 0; i < count; i++) {
    BSWindow *w = app->windows[i];
    found[i] = (bs_found_window){
      .id = w->id, .listed = [listed containsObject:@(w->id)], .subrole = w->subrole.UTF8String,
      .close = w->close, .fullscreen = w->fullscreen_button, .minimize = w->minimize,
    };
  }
  bs_reply_windows(reply, found, count);
  free(found);
}

static void read_focused(BSApp *app, bs_buf *reply) {
  attr a = get_attr(app->ax, (id)kAXFocusedWindowAttribute);
  window_id w = {a.is, 0};
  if (a.is == BS_PRESENT) w = is_element(a.value) ? window_of(element(a.value)) : (window_id){BS_ABSENT, 0};
  if (w.is == BS_TIMEOUT) bs_put_u8(reply, BS_REPLY_TIMEOUT);
  else if (w.is == BS_PRESENT && find_or_add_window(app, w.id, a.value)) bs_reply_u32(reply, BS_REPLY_FOCUSED, w.id);
}

static void read_count(BSApp *app, bs_buf *reply) {
  attr a = get_attr(app->ax, (id)kAXWindowsAttribute);
  if (a.is == BS_TIMEOUT) bs_put_u8(reply, BS_REPLY_TIMEOUT);
  if (a.is != BS_PRESENT || ![a.value isKindOfClass:NSArray.class]) return;
  uint64_t count = 0;
  for (id ax in a.value) {
    if (is_element(ax) && window_of(element(ax)).is == BS_PRESENT) count++;
  }
  bs_reply_u64(reply, BS_REPLY_COUNT, count);
}

static bs_presence get_frame(BSWindow *w, bs_rect *out) {
  attr a[2];
  get_attrs(w->ax, @[ (id)kAXPositionAttribute, (id)kAXSizeAttribute ], kAXCopyMultipleAttributeOptionStopOnError, a);
  if (a[0].is == BS_TIMEOUT || a[1].is == BS_TIMEOUT) return BS_TIMEOUT;
  CGPoint p;
  CGSize s;
  if (!as_struct(a[0], kAXValueTypeCGPoint, &p) || !as_struct(a[1], kAXValueTypeCGSize, &s)) return BS_ABSENT;
  *out = (bs_rect){p.x, p.y, s.width, s.height};
  return BS_PRESENT;
}

static void read_frame(BSWindow *w, bs_buf *reply) {
  bs_rect frame;
  bs_presence is = get_frame(w, &frame);
  if (is == BS_TIMEOUT) bs_put_u8(reply, BS_REPLY_TIMEOUT);
  if (is == BS_PRESENT) bs_reply_frame(reply, frame);
}

static void read_title(BSWindow *w, bs_buf *reply) {
  bs_attr_str title = as_str(get_attr(w->ax, (id)kAXTitleAttribute));
  if (title.is == BS_TIMEOUT) bs_put_u8(reply, BS_REPLY_TIMEOUT);
  if (title.is == BS_PRESENT) bs_reply_str(reply, BS_REPLY_TITLE, title.value);
}

static void read_state(BSWindow *w, bs_buf *reply) {
  attr a[2];
  get_attrs(w->ax, @[ fullscreen, (id)kAXMinimizedAttribute ], 0, a);
  enum { NORMAL, MINIMIZED, FULLSCREEN };  // the cases of `wm.NativeState`, in order
  if (as_bool(a[0]).value) bs_reply_state(reply, FULLSCREEN);
  else if (as_bool(a[1]).value) bs_reply_state(reply, MINIMIZED);
  else if (a[0].is == BS_TIMEOUT || a[1].is == BS_TIMEOUT) bs_put_u8(reply, BS_REPLY_TIMEOUT);
  else bs_reply_state(reply, NORMAL);
}

static bs_attr_button read_button(attr a) {
  if (a.is != BS_PRESENT) return (bs_attr_button){.is = a.is};
  if (!is_element(a.value)) return (bs_attr_button){.is = BS_ABSENT};
  return (bs_attr_button){BS_PRESENT, as_bool(get_attr(a.value, (id)kAXEnabledAttribute))};
}

static bs_attr_bool is_focused_window(BSApp *app, BSWindow *w) {
  attr a = get_attr(app->ax, (id)kAXFocusedWindowAttribute);
  if (a.is == BS_TIMEOUT) return (bs_attr_bool){BS_TIMEOUT, false};
  window_id own = window_of(element(w->ax));
  if (own.is == BS_TIMEOUT) return (bs_attr_bool){BS_TIMEOUT, false};
  window_id focused = is_element(a.value) ? window_of(element(a.value)) : (window_id){BS_ABSENT, 0};
  return (bs_attr_bool){BS_PRESENT, focused.is == BS_PRESENT && focused.id == own.id};
}

static void read_snapshot(BSApp *app, BSWindow *w, const bs_job *job, bs_buf *reply) {
  attr a[9];
  get_attrs(w->ax, @[
    (id)kAXSubroleAttribute, (id)kAXTitleAttribute, (id)kAXIdentifierAttribute, (id)kAXCloseButtonAttribute,
    (id)kAXFullScreenButtonAttribute, (id)kAXZoomButtonAttribute, (id)kAXMinimizeButtonAttribute,
    (id)kAXFocusedAttribute, (id)kAXMainAttribute
  ], 0, a);
  if (bs_job_cancelled(job)) return;
  bs_snapshot s = {
    .subrole = as_str(a[0]), .title = as_str(a[1]), .identifier = as_str(a[2]),
    .close = read_button(a[3]), .fullscreen = read_button(a[4]),
    .zoom = read_button(a[5]), .minimize = read_button(a[6]),
    .is_focused = as_bool(a[7]), .is_main = as_bool(a[8]),
    .is_focused_window_of_app = is_focused_window(app, w),
  };
  bs_reply_snapshot(reply, &s);
}

static void read_window_at(const bs_request *r, bs_buf *reply) {
  id system = CFBridgingRelease(AXUIElementCreateSystemWide());
  AXUIElementRef raw = NULL;
  AXError e = AXUIElementCopyElementAtPosition(element(system), (float)r->x, (float)r->y, &raw);
  id found = CFBridgingRelease(raw);
  if (e != kAXErrorSuccess || !found) return;
  bool in_window = get_attr(found, (id)kAXWindowAttribute).is == BS_PRESENT ||
                   [as_text(get_attr(found, (id)kAXRoleAttribute)) isEqual:(id)kAXWindowRole];
  bs_reply_u64(reply, BS_REPLY_COUNT, in_window);
}

// ---- The dump for `debug-windows`. Same keys as AeroSpace, so its bug reports stay comparable. ----

typedef enum { DUMP_BUTTON, DUMP_WINDOW, DUMP_APP } dump_kind;

static bool dump_ignores(NSString *name, dump_kind kind) {
  static NSSet *everywhere, *button, *app;
  static dispatch_once_t once;
  dispatch_once(&once, ^{
    everywhere = [NSSet setWithArray:@[  // too verbose, endless or localized
      @"AXChildren", @"AXChildrenInNavigationOrder", @"AXFocusableAncestor", (id)kAXHelpAttribute,
      (id)kAXRoleDescriptionAttribute
    ]];
    button = [NSSet setWithArray:@[
      @"AXFrame", (id)kAXEditedAttribute, (id)kAXFocusedAttribute, (id)kAXPositionAttribute, (id)kAXSizeAttribute
    ]];
    app = [NSSet setWithArray:@[ enhanced_ui, @"AXPreferredLanguage", (id)kAXHiddenAttribute ]];
  });
  return [everywhere containsObject:name] || (kind == DUMP_BUTTON && [button containsObject:name]) ||
         (kind == DUMP_APP && [app containsObject:name]);
}

static NSString *error_name(AXError e) {
  switch (e) {
    case kAXErrorSuccess: return @"success";
    case kAXErrorFailure: return @"failure";
    case kAXErrorIllegalArgument: return @"illegalArgument";
    case kAXErrorInvalidUIElement: return @"invalidUIElement";
    case kAXErrorInvalidUIElementObserver: return @"invalidUIElementObserver";
    case kAXErrorCannotComplete: return @"cannotComplete";
    case kAXErrorAttributeUnsupported: return @"attributeUnsupported";
    case kAXErrorActionUnsupported: return @"actionUnsupported";
    case kAXErrorNotificationUnsupported: return @"notificationUnsupported";
    case kAXErrorNotImplemented: return @"notImplemented";
    case kAXErrorNotificationAlreadyRegistered: return @"notificationAlreadyRegistered";
    case kAXErrorNotificationNotRegistered: return @"notificationNotRegistered";
    case kAXErrorAPIDisabled: return @"apiDisabled";
    case kAXErrorNoValue: return @"noValue";
    case kAXErrorParameterizedAttributeUnsupported: return @"parameterizedAttributeUnsupported";
    case kAXErrorNotEnoughPrecision: return @"notEnoughPrecision";
  }
  return @(e).stringValue;
}

static NSDictionary *dump(id ax, dump_kind kind, int depth, const bs_job *job);

static NSString *quoted(attr a) {
  NSString *s = as_text(a);
  return s ? [NSString stringWithFormat:@"\"%@\"", s] : @"nil";
}

static id dump_value(id value, int depth, const bs_job *job) {
  if (!value) return NSNull.null;
  if ([value isKindOfClass:NSArray.class]) {
    NSMutableArray *all = [NSMutableArray new];
    for (id each in value) [all addObject:dump_value(each, depth, job)];
    return all;
  }
  // Booleans become 0 and 1, as in AeroSpace's dumps.
  if ([value isKindOfClass:NSNumber.class] && [@([value longLongValue]) isEqual:value]) {
    return @([value longLongValue]);
  }
  if (is_element(value)) {
    if ([as_text(get_attr(value, (id)kAXRoleAttribute)) isEqual:(id)kAXButtonRole]) {
      return dump(value, DUMP_BUTTON, depth, job);
    }
    window_id w = window_of(element(value));
    if (w.is == BS_PRESENT) {
      attr a[3];
      get_attrs(value, @[ (id)kAXTitleAttribute, (id)kAXRoleAttribute, (id)kAXSubroleAttribute ], 0, a);
      return clean([NSString stringWithFormat:@"AXUIElement(windowId_native=%u, title=%@, role=%@, subrole=%@)",
                                              w.id, quoted(a[0]), quoted(a[1]), quoted(a[2])]);
    }
  }
  return clean([value description]);
}

static void put_list(NSMutableDictionary *into, NSString *key, NSArray<NSString *> *names) {
  if (names.count > 0) into[key] = clean([names componentsJoinedByString:@", "]);
}

static NSDictionary *dump(id ax, dump_kind kind, int depth, const bs_job *job) {
  if (depth > 5) return @{@"dumpAxRecursive infinite recursion" : @YES, @"Aero.synthetic" : @YES};
  NSMutableDictionary *result = [NSMutableDictionary new];
  NSMutableArray *ignored = [NSMutableArray new], *writable = [NSMutableArray new], *failed = [NSMutableArray new];
  CFArrayRef raw_names = NULL;
  AXError e = AXUIElementCopyAttributeNames(element(ax), &raw_names);
  if (e != kAXErrorSuccess) {
    [failed addObject:[NSString stringWithFormat:@"AXUIElementCopyAttributeNames(%@)", error_name(e)]];
  }
  for (NSString *name in (NSArray *)CFBridgingRelease(raw_names)) {
    if (bs_job_cancelled(job)) break;
    if (dump_ignores(name, kind)) {
      [ignored addObject:name];
      continue;
    }
    CFTypeRef raw = NULL;
    e = AXUIElementCopyAttributeValue(element(ax), (__bridge CFStringRef)name, &raw);
    if (e != kAXErrorSuccess) [failed addObject:[NSString stringWithFormat:@"get.%@(%@)", name, error_name(e)]];
    result[clean(name)] = dump_value(CFBridgingRelease(raw), depth + 1, job);
    Boolean settable = false;
    e = AXUIElementIsAttributeSettable(element(ax), (__bridge CFStringRef)name, &settable);
    if (e != kAXErrorSuccess) [failed addObject:[NSString stringWithFormat:@"isWritable.%@(%@)", name, error_name(e)]];
    if (settable) [writable addObject:name];
  }
  put_list(result, @"Aero.AxWritable", writable);
  put_list(result, @"Aero.AxFailed", failed);
  put_list(result, @"Aero.AxIgnored", ignored);
  return result;
}

static void read_dump(id ax, dump_kind kind, const bs_job *job, bs_buf *reply) {
  NSJSONWritingOptions options = NSJSONWritingSortedKeys | NSJSONWritingWithoutEscapingSlashes;
  NSData *json = [NSJSONSerialization dataWithJSONObject:dump(ax, kind, 0, job) options:options error:NULL];
  NSString *text = json ? [[NSString alloc] initWithData:json encoding:NSUTF8StringEncoding] : @"{}";
  bs_reply_str(reply, BS_REPLY_DUMP, text.UTF8String);
}

// An empty reply means absent.
static void read_app(void *state, const bs_request *r, const bs_job *job, bs_buf *reply) {
  BSApp *app = (__bridge BSApp *)state;
  switch (r->kind) {
    case BS_READ_WINDOW_AT: read_window_at(r, reply); return;
    case BS_READ_WINDOWS: read_windows(app, r, job, reply); return;
    case BS_READ_FOCUSED: read_focused(app, reply); return;
    case BS_READ_COUNT: read_count(app, reply); return;
    case BS_READ_DUMP_APP: read_dump(app->ax, DUMP_APP, job, reply); return;
  }
  BSWindow *w = find_window(app, r->id);
  if (!w) return;
  switch (r->kind) {
    case BS_READ_FRAME: read_frame(w, reply); return;
    case BS_READ_TITLE: read_title(w, reply); return;
    case BS_READ_STATE: read_state(w, reply); return;
    case BS_READ_SNAPSHOT: read_snapshot(app, w, job, reply); return;
    case BS_READ_DUMP_WINDOW: read_dump(w->ax, DUMP_WINDOW, job, reply); return;
  }
}

// ---- Writes ----

static void set_size(BSWindow *w, CGSize size) {
  set_attr(w->ax, (id)kAXSizeAttribute, CFBridgingRelease(AXValueCreate(kAXValueTypeCGSize, &size)));
}

// Size, position, size: a window can refuse a size where it is now, or a position with its old size.
static void set_frame(BSWindow *w, const bs_write *change, const bs_job *job) {
  CGSize size = {change->frame.width, change->frame.height};
  CGPoint position = {change->frame.x, change->frame.y};
  if (change->has_size) set_size(w, size);
  if (!change->has_position || bs_job_cancelled(job)) return;
  set_attr(w->ax, (id)kAXPositionAttribute, CFBridgingRelease(AXValueCreate(kAXValueTypeCGPoint, &position)));
  if (change->has_size && !bs_job_cancelled(job)) set_size(w, size);
}

// With AXEnhancedUserInterface on, apps animate every change and end up at wrong places.
static void without_animations(BSApp *app, const bs_job *job, void (^body)(void)) {
  bool on = as_bool(get_attr(app->ax, enhanced_ui)).value;
  if (on) set_attr(app->ax, enhanced_ui, @NO);
  if (!bs_job_cancelled(job)) body();
  if (on) set_attr(app->ax, enhanced_ui, @YES);
}

static void close_window(BSApp *app, BSWindow *w) {
  id button = get_attr(w->ax, (id)kAXCloseButtonAttribute).value;
  if (!is_element(button)) return;
  if (AXUIElementPerformAction(element(button), kAXPressAction) == kAXErrorSuccess) forget_window(app, w);
}

// Raises first, so that the window is on top by the time the app is active.
static void focus(BSApp *app, BSWindow *w, const bs_job *job) {
  set_attr(w->ax, (id)kAXMainAttribute, @YES);
  AXUIElementPerformAction(element(w->ax), kAXRaiseAction);
  if (!bs_job_cancelled(job)) [app->app activateWithOptions:0];
}

// Centres every window on its monitor, at the size it had when it was found.
static void restore(BSApp *app, const bs_job *job) {
  for (BSWindow *w in app->windows) {
    bs_rect now = {0};
    get_frame(w, &now);
    bs_rect screen = bs_visible_rect_near(now.x + now.width / 2, now.y + now.height / 2);
    CGSize size = w->size.width > 0 ? w->size : CGSizeMake(screen.width, screen.height);
    bs_write change = {
      .has_position = true, .has_size = true,
      .frame = {screen.x + (screen.width - size.width) / 2, screen.y + (screen.height - size.height) / 2,
                size.width, size.height},
    };
    set_frame(w, &change, job);
  }
}

static void write_app(void *state, const bs_write *change, const bs_job *job) {
  BSApp *app = (__bridge BSApp *)state;
  if (change->kind == BS_WRITE_RESTORE) {
    without_animations(app, job, ^{ restore(app, job); });
    return;
  }
  BSWindow *w = find_window(app, change->id);
  if (!w) return;
  if (change->kind == BS_WRITE_FRAME) without_animations(app, job, ^{ set_frame(w, change, job); });
  switch (change->kind) {
    case BS_WRITE_FULLSCREEN: set_attr(w->ax, fullscreen, @(change->on)); return;
    case BS_WRITE_MINIMIZED: set_attr(w->ax, (id)kAXMinimizedAttribute, @(change->on)); return;
    case BS_WRITE_CLOSE: close_window(app, w); return;
    case BS_WRITE_FOCUS: focus(app, w, job); return;
  }
}

const bs_backend bs_ax_backend = {open_app, close_app, app_gone, read_app, write_app};

void bs_ax_set_timeout(void) {
  id system = CFBridgingRelease(AXUIElementCreateSystemWide());
  AXUIElementSetMessagingTimeout(element(system), 1);  // for all requests of this process
}
