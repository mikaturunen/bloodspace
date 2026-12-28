// Builds the menu, the label and the views without showing anything. run.sh runs it.
#import "../shim_ui.h"
#import "stubs.h"
#import <dlfcn.h>
#import <objc/runtime.h>

static int failures;

static void check(BOOL ok, NSString *what, int line) {
  if (ok) return;
  failures++;
  fprintf(stderr, "test_ui.m:%d: FAILED: %s\n", line, what.UTF8String);
}
#define CHECK(condition) check((condition), @#condition, __LINE__)
#define CHECK_EQUAL(got, want) check_equal((got), (want), __LINE__)

static void check_equal(id got, id want, int line) {
  if (got == want || [got isEqual:want]) return;
  check(NO, [NSString stringWithFormat:@"got  %@\n                      want %@", got, want], line);
}

// Refuses to quit, and counts the attempts.
@interface TestDelegate : NSObject <NSApplicationDelegate>
@property int quits;
@end
@implementation TestDelegate
- (NSApplicationTerminateReply)applicationShouldTerminate:(__unused NSApplication *)app {
  _quits++;
  return NSTerminateCancel;
}
@end

static BSModel *sample(void) {
  BSModel *model = [BSModel new];
  NSString *path = [@(__FILE__).stringByDeletingLastPathComponent stringByAppendingPathComponent:@"tray.json"];
  CHECK([model updateFromJSON:[NSData dataWithContentsOfFile:path]]);
  model.permission = BSPermissionGranted;
  return model;
}

// Stands in for the user defaults, which would write to the user's own preferences.
@interface TestDefaults : NSObject
@property NSMutableDictionary *values;
@end
@implementation TestDefaults
- (NSString *)stringForKey:(NSString *)key {
  return _values[key];
}
- (void)setObject:(id)value forKey:(NSString *)key {
  _values[key] = value;
}
@end

static TestDefaults *defaults;

static void replace_user_defaults(void) {
  defaults = [TestDefaults new];
  defaults.values = [NSMutableDictionary new];
  Method standard = class_getClassMethod(NSUserDefaults.class, @selector(standardUserDefaults));
  static IMP original;
  original = method_getImplementation(standard);
  // AppKit asks for the real ones, so only the shim, which is in this program, gets these.
  method_setImplementation(standard, imp_implementationWithBlock(^id(id class) {
    Dl_info caller = {0}, own = {0};
    dladdr(__builtin_return_address(0), &caller);
    dladdr(&replace_user_defaults, &own);
    return caller.dli_fbase == own.dli_fbase ? defaults : ((id (*)(id, SEL))original)(class, @selector(standardUserDefaults));
  }));
}

// MARK: Menu

// One line per item: state, title, shortcut, and "-" if it's disabled.
static NSString *describe(NSMenuItem *item) {
  if (item.separatorItem) return @"---";
  NSMutableString *line = [NSMutableString stringWithString:item.title];
  if (item.state == NSControlStateValueOn) [line insertString:@"* " atIndex:0];
  if (item.keyEquivalent.length) {
    CHECK(item.keyEquivalentModifierMask == NSEventModifierFlagCommand);
    [line appendFormat:@" [%@]", item.keyEquivalent];
  }
  if (!item.enabled) [line appendString:@" (text)"];
  return line;
}

static NSArray<NSString *> *describe_menu(NSMenu *menu) {
  NSMutableArray *lines = [NSMutableArray new];
  for (NSMenuItem *item in menu.itemArray) [lines addObject:describe(item)];
  return lines;
}

static NSMenu *menu_for(BSModel *model) {
  NSMenu *menu = [NSMenu new];
  bs_ui_fill_menu(menu, model);
  return menu;
}

static void click(NSMenu *menu, NSString *prefix) {
  for (NSMenuItem *item in menu.itemArray) {
    if (![item.title hasPrefix:prefix]) continue;
    CHECK(item.enabled && [NSApp sendAction:item.action to:item.target from:item]);
    return;
  }
  check(NO, [@"no menu item " stringByAppendingString:prefix], __LINE__);
}

static NSString *open_config(void) {
  return [NSString stringWithFormat:@"Open config in '%@' [,]", bs_ui_config_editor().lastPathComponent];
}

static void test_menu_structure(void) {
  BSModel *model = sample();
  NSArray *head = @[ @"Bloodspace v0.0.0-SNAPSHOT SNAPSHO (text)", @"Copy to clipboard [c]", @"---" ];
  NSArray *warnings = @[ @"Config contains warnings...", @"---" ];
  NSArray *workspaces = @[
    @"Workspaces: (text)", @"* 1 - Safari, \"Quoted\\App\"", @"web - Firefox", @"3 - Mail", @"4", @"---"
  ];
  NSString *settings = @"Experimental UI Settings (No stability guarantees)";
  NSArray *tail = @[ @"Disable [e]", settings, open_config(), @"Reload config [r]", @"Quit Bloodspace [q]" ];
  NSArray *all = [[[head arrayByAddingObjectsFromArray:warnings] arrayByAddingObjectsFromArray:workspaces] arrayByAddingObjectsFromArray:tail];
  CHECK_EQUAL(describe_menu(menu_for(model)), all);

  model.config_has_warnings = NO;
  model.accessibility_lost = YES;
  CHECK_EQUAL(describe_menu(menu_for(model))[3],
              @"Bloodspace lost macOS accessibility permission, likely due to an update. Restart...");
  CHECK_EQUAL([describe_menu(menu_for(model)) subarrayWithRange:NSMakeRange(4, 7)], [@[ @"---" ] arrayByAddingObjectsFromArray:workspaces]);

  model.accessibility_lost = NO;
  model.config_has_warnings = YES;
  model.enabled = NO;
  NSArray *disabled = @[ @"Enable [e]", settings, open_config(), @"Quit Bloodspace [q]" ];
  CHECK_EQUAL(describe_menu(menu_for(model)), [head arrayByAddingObjectsFromArray:disabled]);

  model.permission = BSPermissionWaiting;
  NSArray *waiting = @[ @"Bloodspace needs macOS permission to move windows", @"---", @"Quit Bloodspace [q]" ];
  CHECK_EQUAL(describe_menu(menu_for(model)), [head arrayByAddingObjectsFromArray:waiting]);
}

static void test_menu_events(TestDelegate *delegate) {
  NSMenu *menu = menu_for(sample());
  click(menu, @"web");
  click(menu, @"Disable");
  click(menu, @"Reload config");
  click(menu, @"Config contains warnings");
  click(menu, @"Open config in");
  NSArray *want = @[
    [NSString stringWithFormat:@"%d %d 0 web", BS_MENU, BS_MENU_FOCUS_WORKSPACE],
    [NSString stringWithFormat:@"%d %d 0 -", BS_MENU, BS_MENU_TOGGLE_ENABLED],
    [NSString stringWithFormat:@"%d %d 0 -", BS_MENU, BS_MENU_RELOAD_CONFIG],
    [NSString stringWithFormat:@"%d %d 1 -", BS_MENU, BS_MENU_RELOAD_CONFIG],
    [NSString stringWithFormat:@"%d %d 0 -", BS_MENU, BS_MENU_OPEN_CONFIG],
  ];
  CHECK_EQUAL(bs_test_take_events(), want);
  click(menu, @"Quit");
  CHECK(delegate.quits == 1);
  CHECK_EQUAL(bs_test_take_events(), @[]);
}

static NSMenu *styles_in(NSMenu *menu) {
  return [menu itemWithTitle:@"Experimental UI Settings (No stability guarantees)"].submenu;
}

static void test_style_menu(void) {
  NSArray *want = @[
    @"Menu bar style (macOS 14 or later): (text)", @"*  -  Monospaced font", @" -  System font", @" -  Square images",
    @" -  i3 style grouped", @" -  i3 style ordered"
  ];
  CHECK_EQUAL(describe_menu(styles_in(menu_for(sample()))), want);
  click(styles_in(menu_for(sample())), @" -  i3 style ordered");
  CHECK_EQUAL(bs_ui_current_style(), BSStyleI3Ordered);
  CHECK_EQUAL(describe_menu(styles_in(menu_for(sample())))[5], @"*  -  i3 style ordered");
  for (NSUInteger i = 1; i < 6; i++) CHECK([styles_in(menu_for(sample())) itemAtIndex:(NSInteger)i].image != nil);
  CHECK_EQUAL(defaults.values, @{@"displayStyle" : @"i3Ordered"});
  defaults.values[@"displayStyle"] = @"no such style";
  CHECK_EQUAL(bs_ui_current_style(), BSStyleMonospacedText);
  CHECK_EQUAL(bs_test_take_events(), @[]);
}

// MARK: Label

// Draws at the double size that a Retina display uses.
static NSBitmapImageRep *pixels(NSSize size, NSString *name, void (^draw)(void)) {
  NSBitmapImageRep *rep = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL
                                                                  pixelsWide:(NSInteger)ceil(size.width * 2)
                                                                  pixelsHigh:(NSInteger)ceil(size.height * 2)
                                                               bitsPerSample:8
                                                             samplesPerPixel:4
                                                                    hasAlpha:YES
                                                                    isPlanar:NO
                                                              colorSpaceName:NSDeviceRGBColorSpace
                                                                 bytesPerRow:0
                                                                bitsPerPixel:0];
  rep.size = size;
  [NSGraphicsContext saveGraphicsState];
  NSGraphicsContext.currentContext = [NSGraphicsContext graphicsContextWithBitmapImageRep:rep];
  draw();
  [NSGraphicsContext restoreGraphicsState];
  const char *dir = getenv("BS_TEST_PICTURES");
  if (dir) {
    NSData *png = [rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
    [png writeToFile:[NSString stringWithFormat:@"%s/%@.png", dir, name] atomically:YES];
  }
  return rep;
}

static NSBitmapImageRep *label_pixels(BSModel *model, BSStyle style, NSString *name) {
  NSImage *image = bs_ui_label(model, style);
  CHECK(image != nil);
  return pixels(image.size, name, ^{ [image drawInRect:(NSRect){NSZeroPoint, image.size}]; });
}

static CGFloat alpha_at(NSBitmapImageRep *rep, NSInteger x, NSInteger y) {
  return [rep colorAtX:x y:y].alphaComponent;
}

static CGFloat coverage(NSBitmapImageRep *rep) {
  CGFloat sum = 0;
  for (NSInteger x = 0; x < rep.pixelsWide; x++) {
    for (NSInteger y = 0; y < rep.pixelsHigh; y++) sum += alpha_at(rep, x, y);
  }
  return sum / (CGFloat)(rep.pixelsWide * rep.pixelsHigh);
}

static CGFloat strongest(NSBitmapImageRep *rep, NSInteger from_x) {
  CGFloat most = 0;
  for (NSInteger x = from_x; x < rep.pixelsWide; x++) {
    for (NSInteger y = 0; y < rep.pixelsHigh; y++) most = MAX(most, alpha_at(rep, x, y));
  }
  return most;
}

static BSTrayItem *item(NSString *name, BOOL is_mode, BOOL active, BOOL fullscreen) {
  BSTrayItem *i = [BSTrayItem new];
  i.name = name;
  i.is_mode = is_mode;
  i.active = active;
  i.has_fullscreen_windows = fullscreen;
  return i;
}

static BSModel *with_items(NSArray<BSTrayItem *> *items) {
  BSModel *model = [BSModel new];
  model.items = items;
  model.text = @"x";
  return model;
}

static void test_symbol_names(void) {
  CHECK_EQUAL(bs_ui_symbol_name(item(@"1", NO, YES, NO)), @"1.square.fill");
  CHECK_EQUAL(bs_ui_symbol_name(item(@"50", NO, NO, NO)), @"50.square");
  CHECK_EQUAL(bs_ui_symbol_name(item(@"Q", NO, NO, NO)), @"q.square");
  CHECK_EQUAL(bs_ui_symbol_name(item(@"R", YES, YES, NO)), @"r.circle");
  for (NSString *name in @[ @"51", @"-1", @"q", @"AB", @"", @"É", @"1.5", @"99999999999999999999", @"1\n" ]) {
    CHECK_EQUAL(bs_ui_symbol_name(item(name, NO, NO, NO)), nil);
  }
}

static void test_label_boxes(void) {
  NSBitmapImageRep *active = label_pixels(with_items(@[ item(@"web", NO, YES, NO) ]), BSStyleSquares, @"active");
  NSBitmapImageRep *inactive = label_pixels(with_items(@[ item(@"web", NO, NO, NO) ]), BSStyleSquares, @"inactive");
  NSBitmapImageRep *fullscreen = label_pixels(with_items(@[ item(@"web", NO, NO, YES) ]), BSStyleSquares, @"fullscreen");
  CHECK(active.pixelsHigh == 40 && inactive.pixelsHigh == 40 && fullscreen.pixelsHigh == 48);
  CHECK(active.pixelsWide == inactive.pixelsWide && fullscreen.pixelsWide == active.pixelsWide + 8);
  // Filled with the name cut out, against an outline.
  CHECK(alpha_at(active, 4, 20) > 0.99 && alpha_at(inactive, 4, 20) < 0.01);
  CHECK(coverage(active) > 0.5 && coverage(active) < 0.9);
  CHECK(coverage(inactive) > 0.1 && coverage(inactive) < 0.5);
  // The name must be cut out of the box only, not out of what is behind the picture.
  NSImage *image = bs_ui_label(with_items(@[ item(@"web", NO, YES, NO) ]), BSStyleSquares);
  NSBitmapImageRep *on_white = pixels(image.size, @"on-white", ^{
    [NSColor.whiteColor set];
    NSRectFill((NSRect){NSZeroPoint, image.size});
    [image drawInRect:(NSRect){NSZeroPoint, image.size}];
  });
  CHECK(coverage(on_white) > 0.999);
}

static void test_label_styles(void) {
  BSModel *model = sample();
  for (BSStyle style in bs_ui_styles()) {
    for (NSNumber *warnings in @[ @NO, @YES ]) {
      model.config_has_warnings = warnings.boolValue;
      NSString *name = [NSString stringWithFormat:@"%@%@", style, warnings.boolValue ? @"-warnings" : @""];
      NSBitmapImageRep *rep = label_pixels(model, style, name);
      CHECK(coverage(rep) > 0.05);
      CHECK(bs_ui_label(model, style).template);
      CHECK_EQUAL(bs_ui_label(model, style).accessibilityDescription, model.text);
    }
    CGFloat with = bs_ui_label(model, style).size.width;
    model.config_has_warnings = NO;
    CHECK(with == bs_ui_label(model, style).size.width + 23);
    model.accessibility_lost = YES;
    CHECK(with == bs_ui_label(model, style).size.width);
    model.accessibility_lost = NO;
  }
  // The groups add workspace 3, which is hidden, and not 4, which is empty.
  CGFloat squares = bs_ui_label(model, BSStyleSquares).size.width, i3 = bs_ui_label(model, BSStyleI3).size.width;
  CHECK(i3 > squares + 23 && i3 < squares + 40);
  NSBitmapImageRep *grouped = label_pixels(model, BSStyleI3, @"i3"), *ordered = label_pixels(model, BSStyleI3Ordered, @"i3Ordered");
  CHECK(fabs(strongest(grouped, grouped.pixelsWide - 38) - 0.6) < 0.02);
  CHECK(fabs(strongest(ordered, ordered.pixelsWide - 38) - 0.5) < 0.02);
}

static void test_label_text(void) {
  BSModel *model = [BSModel new];
  for (BSStyle style in bs_ui_styles()) CHECK(bs_ui_label(model, style) == nil);
  model.text = @"iii";
  CHECK(bs_ui_label(model, BSStyleMonospacedText).size.width > bs_ui_label(model, BSStyleSystemText).size.width);
  model.text = @"😀";
  CHECK(!bs_ui_label(model, BSStyleSystemText).template);
  BSModel *emoji = with_items(@[ item(@"😀", NO, YES, NO) ]);
  CHECK(!bs_ui_label(emoji, BSStyleSquares).template);
  NSBitmapImageRep *rep = label_pixels(emoji, BSStyleSquares, @"emoji");
  NSColor *middle = [rep colorAtX:rep.pixelsWide / 2 y:14];
  CHECK(middle.redComponent > middle.blueComponent + 0.2);
  // A number that has no symbol is drawn as a box.
  CHECK(coverage(label_pixels(with_items(@[ item(@"+5", NO, YES, NO) ]), BSStyleSquares, @"plus5")) > 0.5);
}

// MARK: Windows

static id find_view(NSView *root, BOOL (^test)(NSView *)) {
  if (test(root)) return root;
  for (NSView *child in root.subviews) {
    NSView *found = find_view(child, test);
    if (found) return found;
  }
  return nil;
}

static NSButton *find_button(NSWindow *window, NSString *prefix) {
  return find_view(window.contentView, ^BOOL(NSView *view) {
    return [view isKindOfClass:NSButton.class] && [((NSButton *)view).title hasPrefix:prefix];
  });
}

static void test_message_window(void) {
  NSString *body = @"Parsed '/a' with 1 warning(s).\n\n\ttab, 😀 and %s %@\n";
  NSWindow *window = bs_ui_message_window(@"Bloodspace Config Diagnostics", body, YES);
  CHECK(!window.visible && window.level == NSFloatingWindowLevel);
  CHECK(!(window.styleMask & NSWindowStyleMaskMiniaturizable) && (window.styleMask & NSWindowStyleMaskClosable));
  NSTextView *text = find_view(window.contentView, ^BOOL(NSView *view) { return [view isKindOfClass:NSTextView.class]; });
  CHECK_EQUAL(text.string, body);
  CHECK(text.font.fixedPitch && text.selectable && !text.editable);
  NSString *many = [@"" stringByPaddingToLength:200000 withString:@"a long line of text " startingAtIndex:0];
  bs_ui_message_window(@"t", many, NO);
  CHECK_EQUAL(text.string, many);
  bs_ui_message_window(@"Bloodspace Config Diagnostics", body, YES);

  NSButton *reload = find_button(window, @"Reload config"), *open = find_button(window, @"Open config in"), *close = find_button(window, @"Close");
  CHECK_EQUAL(reload.keyEquivalent, @"r");
  CHECK_EQUAL(open.keyEquivalent, @",");
  CHECK_EQUAL(close.keyEquivalent, @"\r");
  [reload performClick:nil];
  bs_ui_message_window(@"t", body, NO);
  [reload performClick:nil];
  [open performClick:nil];
  NSArray *want = @[
    [NSString stringWithFormat:@"%d %d 1 -", BS_MENU, BS_MENU_RELOAD_CONFIG],
    [NSString stringWithFormat:@"%d %d 0 -", BS_MENU, BS_MENU_RELOAD_CONFIG],
    [NSString stringWithFormat:@"%d %d 0 -", BS_MENU, BS_MENU_OPEN_CONFIG],
  ];
  CHECK_EQUAL(bs_test_take_events(), want);

  __block int closes = 0;
  // The window isn't open, so AppKit has nothing to close or to report. Counts the calls instead.
  class_addMethod(window.class, @selector(close), imp_implementationWithBlock(^(__unused id me) { closes++; }), "v@:");
  [close performClick:nil];
  CHECK(closes == 1);
  for (NSString *key in @[ @"\r", @"\x03" ]) {
    [text keyDown:[NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint modifierFlags:0 timestamp:0 windowNumber:0
                                    context:nil characters:key charactersIgnoringModifiers:key isARepeat:NO keyCode:36]];
  }
  CHECK(closes == 3);

  bs_ui_model().enabled = NO;
  bs_ui_message_window_update_buttons();
  CHECK(reload.hiddenOrHasHiddenAncestor && !open.hiddenOrHasHiddenAncestor);
  bs_ui_model().enabled = YES;
  bs_ui_message_window_update_buttons();
  CHECK(!reload.hiddenOrHasHiddenAncestor);
  bs_ui_message_window(@"Bloodspace Config Diagnostics", body, YES);
  [window layoutIfNeeded];
  NSView *content = window.contentView;
  CHECK(NSContainsRect(content.bounds, [text.enclosingScrollView convertRect:text.enclosingScrollView.bounds toView:content]));
  CHECK(NSHeight(text.enclosingScrollView.frame) > 100);
  CGFloat x = 0, bottom = NSMinY(text.enclosingScrollView.frame);
  for (NSButton *b in @[ reload, open, close ]) {
    NSRect frame = [b convertRect:b.bounds toView:content];
    CHECK(NSMinX(frame) > x && NSMinY(frame) > 0 && NSMaxY(frame) < bottom);
    x = NSMaxX(frame);
  }
  CHECK(x > NSWidth(content.bounds) - 40 && x < NSWidth(content.bounds));
  pixels(content.bounds.size, @"message", ^{ [content displayRectIgnoringOpacity:content.bounds inContext:NSGraphicsContext.currentContext]; });
}

static NSBitmapImageRep *view_pixels(NSView *view, NSString *name) {
  return pixels(view.bounds.size, name, ^{ [view displayRectIgnoringOpacity:view.bounds inContext:NSGraphicsContext.currentContext]; });
}

static void test_floating_views(void) {
  CHECK_EQUAL(bs_ui_volume_symbol(0), @"speaker.slash.fill");
  CHECK_EQUAL(bs_ui_volume_symbol(0.01), @"speaker.fill");
  CHECK_EQUAL(bs_ui_volume_symbol(0.25), @"speaker.1.fill");
  CHECK_EQUAL(bs_ui_volume_symbol(0.5), @"speaker.2.fill");
  CHECK_EQUAL(bs_ui_volume_symbol(0.75), @"speaker.3.fill");
  CHECK_EQUAL(bs_ui_volume_symbol(1), @"speaker.3.fill");
  NSView *view = bs_ui_volume_view(0.5);
  view.appearance = [NSAppearance appearanceNamed:NSAppearanceNameAqua];
  NSBitmapImageRep *half = view_pixels(view, @"volume");
  // Rows count from the top: grey above the middle, black below.
  CHECK([half colorAtX:50 y:150].redComponent > 0.3 && [half colorAtX:50 y:250].redComponent < 0.05);
  CHECK(alpha_at(half, 0, 0) < 0.01);
  NSView *badge = bs_ui_secure_input_view();
  badge.appearance = [NSAppearance appearanceNamed:NSAppearanceNameAqua];
  NSBitmapImageRep *lock = view_pixels(badge, @"secure");
  CHECK(coverage(lock) > 0.6);
  // A white shield with the lock left out in the middle.
  CHECK([lock colorAtX:33 y:50].redComponent > 0.9 && [lock colorAtX:50 y:55].redComponent < 0.9);
  NSView *open = bs_ui_secure_input_view();
  [open setValue:@"Some App, PID: 42" forKey:@"owner"];
  open.frame = NSMakeRect(0, 0, 440, 145);
  CHECK(coverage(view_pixels(open, @"secure-open")) > 0.9);
}

static void test_secure_input_owner(void) {
  NSString *console = (__bridge NSString *)kCGSessionOnConsoleKey, *pid = @"kCGSSessionSecureInputPID";
  CHECK(bs_ui_secure_input_owner(@[]) == 0);
  CHECK(bs_ui_secure_input_owner(@[ @{console : @YES} ]) == 0);
  CHECK(bs_ui_secure_input_owner(@[ @{console : @NO, pid : @7}, @{console : @YES, pid : @42} ]) == 42);
  CHECK(bs_ui_secure_input_owner(@[ @{console : @YES, pid : @0} ]) == 0);
  CHECK(bs_ui_secure_input_owner(@[ @{console : @YES, pid : @(1LL << 40)} ]) == 0);
}

// MARK: The rest

static void spin(void) {
  CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.05, false);
}

static void test_main_thread_blocks(void) {
  __block BOOL inner = NO, seen_inside = NO;
  bs_ui_on_main(^{
    bs_ui_on_main(^{ inner = YES; });
    // What an open alert does.
    CFRunLoopRunInMode((__bridge CFStringRef)NSModalPanelRunLoopMode, 0.05, false);
    seen_inside = inner;
  });
  spin();
  CHECK(seen_inside);
}

static void test_set_tray(void) {
  const char *json = "{\"text\":\"hi\",\"items\":[],\"enabled\":false,\"workspaces\":[],\"config_has_warnings\":false}";
  bs_ui_set_tray((const uint8_t *)json, strlen(json));
  spin();
  CHECK_EQUAL(bs_ui_model().text, @"hi");
  CHECK(!bs_ui_model().enabled);
  bs_ui_set_tray((const uint8_t *)"{", 1);
  spin();
  CHECK_EQUAL(bs_ui_model().text, @"hi");
  bs_ui_accessibility_lost();
  spin();
  CHECK(bs_ui_model().accessibility_lost);
  bs_ui_show_message(NULL, 0, NULL, 0, false);
  bs_ui_show_secure_input(false);
  spin();
  CHECK(NSApp.windows.count == 0 || ![[NSApp.windows valueForKey:@"visible"] containsObject:@YES]);
}

static void test_app_functions(void) {
  uint8_t out[64];
  CHECK(bs_app_args(out, sizeof out) == 0);
  bs_app_set_args(3, (char *[]){"app", "", "--read-only"});
  CHECK(bs_app_args(NULL, 0) == 17);
  CHECK(bs_app_args(out, sizeof out) == 17 && memcmp(out, "app\0\0--read-only", 17) == 0);
  memset(out, 'x', sizeof out);
  CHECK(bs_app_args(out, 5) == 17 && out[5] == 'x');
  CHECK(!bs_app_is_running((const uint8_t *)"bloodspace.no-such-app", 22));
  CHECK(!bs_app_is_running(NULL, 0));
  CHECK(bs_app_is_running((const uint8_t *)"com.apple.finder", 16));
  CHECK(![bs_ui_config_editor().lastPathComponent isEqual:@"Xcode.app"]);
  CHECK_EQUAL(bs_ui_editor_for([NSURL fileURLWithPath:@"/no/such.unknown-type"]).lastPathComponent, @"TextEdit.app");
}

// Runs last. The main thread is busy here, so the alert can't open.
static void test_cancelled_question(void) {
  bs_app_cancel_waits();
  CHECK(!bs_ui_ask_to_restore());
  bs_app_show_error((const uint8_t *)"text", 4);
}

int main(void) {
  @autoreleasepool {
    [NSApplication sharedApplication];
    TestDelegate *delegate = [TestDelegate new];
    NSApp.delegate = delegate;
    replace_user_defaults();
    test_menu_structure();
    test_menu_events(delegate);
    test_style_menu();
    test_symbol_names();
    test_label_boxes();
    test_label_styles();
    test_label_text();
    test_message_window();
    test_floating_views();
    test_secure_input_owner();
    test_main_thread_blocks();
    test_set_tray();
    test_app_functions();
    test_cancelled_question();
    CHECK_EQUAL([[bs_ui_main_menu() itemAtIndex:1].submenu itemAtIndex:0].keyEquivalent, @"c");
  }
  if (failures) return 1;
  puts("ok: test_ui");
  return 0;
}
