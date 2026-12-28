// The message window, the volume display and the secure input badge.
#import "shim_ui.h"
#import <Carbon/Carbon.h>
#import <IOKit/IOKitLib.h>
#import <libproc.h>

BS_LINK(Carbon);
BS_LINK(IOKit);

static NSString *string_from(const uint8_t *bytes, size_t len) {
  return [[NSString alloc] initWithBytes:bytes length:len encoding:NSUTF8StringEncoding] ?: @"";
}

static BOOL is_dark(NSView *view) {
  NSAppearanceName name = [view.effectiveAppearance
      bestMatchFromAppearancesWithNames:@[ NSAppearanceNameAqua, NSAppearanceNameDarkAqua ]];
  return [name isEqual:NSAppearanceNameDarkAqua];
}

// MARK: Message window

@interface BSMessageText : NSTextView
@end
@implementation BSMessageText
- (void)keyDown:(NSEvent *)event {
  NSString *keys = event.charactersIgnoringModifiers;
  BOOL enter = [keys isEqual:@"\r"] || [keys isEqual:@"\x03"];
  if (enter) [self.window close];
  else [super keyDown:event];
}
@end

@interface BSMessageWindow : NSWindow
@property(nonatomic) NSTextField *heading;
@property(nonatomic) BSMessageText *text;
@property(nonatomic) NSView *reloadGroup;
@property(nonatomic) BOOL hasWarnings;
@end

static NSButton *button(NSString *title, id target, SEL action, NSString *key, NSEventModifierFlags modifiers) {
  NSButton *b = [NSButton buttonWithTitle:title target:target action:action];
  b.keyEquivalent = key;
  b.keyEquivalentModifierMask = modifiers;
  return b;
}

// A button in a box, with its shortcut above it.
static NSView *shortcut_group(NSView *hint, NSButton *b) {
  NSStackView *stack = [NSStackView stackViewWithViews:@[ hint, b ]];
  stack.orientation = NSUserInterfaceLayoutOrientationVertical;
  stack.alignment = NSLayoutAttributeTrailing;
  stack.spacing = 6;
  stack.edgeInsets = NSEdgeInsetsMake(6, 6, 6, 6);
  NSBox *box = [NSBox new];
  box.titlePosition = NSNoTitle;
  stack.translatesAutoresizingMaskIntoConstraints = NO;
  [box.contentView addSubview:stack];
  // A box doesn't take the size of its content by itself.
  [NSLayoutConstraint activateConstraints:@[
    [stack.leadingAnchor constraintEqualToAnchor:box.leadingAnchor],
    [stack.trailingAnchor constraintEqualToAnchor:box.trailingAnchor],
    [stack.topAnchor constraintEqualToAnchor:box.topAnchor],
    [stack.bottomAnchor constraintEqualToAnchor:box.bottomAnchor],
  ]];
  return box;
}

static NSTextField *hint(NSString *text) {
  NSTextField *label = [NSTextField labelWithString:text];
  label.textColor = NSColor.secondaryLabelColor;
  return label;
}

static NSImageView *symbol_view(NSString *name, CGFloat size, NSColor *color) {
  NSImageView *view = [NSImageView imageViewWithImage:[NSImage imageWithSystemSymbolName:name accessibilityDescription:nil]];
  view.symbolConfiguration = [NSImageSymbolConfiguration configurationWithPointSize:size weight:NSFontWeightRegular];
  view.contentTintColor = color;
  return view;
}

@implementation BSMessageWindow
- (instancetype)init {
  NSWindowStyleMask style = NSWindowStyleMaskTitled | NSWindowStyleMaskClosable | NSWindowStyleMaskResizable;
  if (!(self = [super initWithContentRect:NSMakeRect(0, 0, 720, 400) styleMask:style backing:NSBackingStoreBuffered defer:YES])) return nil;
  self.releasedWhenClosed = NO;
  self.title = BS_APP_NAME;
  self.level = NSFloatingWindowLevel;
  self.contentMinSize = NSMakeSize(480, 200);
  self.contentMaxSize = NSMakeSize(960, CGFLOAT_MAX);
  self.contentView = [self makeContent];
  self.initialFirstResponder = _text;
  return self;
}

- (NSView *)makeContent {
  _heading = [NSTextField wrappingLabelWithString:@""];
  _heading.selectable = YES;
  NSStackView *header = [NSStackView stackViewWithViews:@[
    symbol_view(@"exclamationmark.triangle.fill", 48, NSColor.systemYellowColor), _heading
  ]];
  header.spacing = 16;
  NSScrollView *scroll = [self makeScroll];
  NSStackView *buttons = [self makeButtons];
  NSStackView *content = [NSStackView stackViewWithViews:@[ header, scroll, buttons ]];
  content.orientation = NSUserInterfaceLayoutOrientationVertical;
  content.alignment = NSLayoutAttributeLeading;
  content.spacing = 16;
  content.edgeInsets = NSEdgeInsetsMake(16, 16, 16, 16);
  for (NSView *view in @[ scroll, buttons ]) {
    [view.trailingAnchor constraintEqualToAnchor:content.trailingAnchor constant:-16].active = YES;
  }
  return content;
}

- (NSScrollView *)makeScroll {
  NSScrollView *scroll = [NSScrollView new];
  _text = [[BSMessageText alloc] initWithFrame:NSMakeRect(0, 0, 680, 200)];
  _text.editable = NO;
  _text.selectable = YES;
  _text.font = [NSFont monospacedSystemFontOfSize:12 weight:NSFontWeightRegular];
  _text.textColor = NSColor.textColor;
  _text.drawsBackground = NO;
  _text.textContainerInset = NSMakeSize(12, 12);
  _text.autoresizingMask = NSViewWidthSizable;
  scroll.documentView = _text;
  scroll.hasVerticalScroller = YES;
  scroll.backgroundColor = NSColor.controlBackgroundColor;
  scroll.wantsLayer = YES;
  scroll.layer.cornerRadius = 8;
  [scroll setContentHuggingPriority:1 forOrientation:NSLayoutConstraintOrientationVertical];
  return scroll;
}

- (NSStackView *)makeButtons {
  NSString *editor = bs_ui_config_editor().lastPathComponent;
  NSButton *reload = button(@"Reload config", self, @selector(reloadConfig:), @"r", NSEventModifierFlagCommand);
  NSButton *open = button([NSString stringWithFormat:@"Open config in '%@'", editor], self, @selector(openConfig:), @",", NSEventModifierFlagCommand);
  NSButton *close = button(@"Close", self, @selector(close), @"\r", 0);
  _reloadGroup = shortcut_group(hint(@"\u2318 R"), reload);
  NSStackView *buttons = [NSStackView new];
  [buttons addView:_reloadGroup inGravity:NSStackViewGravityTrailing];
  [buttons addView:shortcut_group(hint(@"\u2318 ,"), open) inGravity:NSStackViewGravityTrailing];
  [buttons addView:shortcut_group(symbol_view(@"return.left", 13, NSColor.secondaryLabelColor), close)
         inGravity:NSStackViewGravityTrailing];
  return buttons;
}

- (void)reloadConfig:(__unused id)sender {
  bs_ui_post_menu(BS_MENU_RELOAD_CONFIG, _hasWarnings, nil);
}

- (void)openConfig:(__unused id)sender {
  bs_ui_post_menu(BS_MENU_OPEN_CONFIG, false, nil);
}
@end

static BSMessageWindow *message_window;

void bs_ui_message_window_update_buttons(void) {
  message_window.reloadGroup.hidden = !bs_ui_model().enabled;
}

NSWindow *bs_ui_message_window(NSString *title, NSString *body, BOOL has_warnings) {
  if (!message_window) message_window = [BSMessageWindow new];
  message_window.heading.stringValue = title;
  message_window.text.string = body;
  message_window.hasWarnings = has_warnings;
  bs_ui_message_window_update_buttons();
  return message_window;
}

static BOOL message_is_shown(NSString *title, NSString *body) {
  return message_window.visible && [message_window.heading.stringValue isEqual:title] && [message_window.text.string isEqual:body];
}

void bs_ui_show_message(const uint8_t *title, size_t title_len, const uint8_t *body, size_t body_len, bool has_warnings) {
  NSString *head = string_from(title, title_len), *text = string_from(body, body_len);
  bs_ui_on_main(^{
    if (!text.length) {
      [message_window close];
      return;
    }
    if (message_is_shown(head, text)) return;
    NSWindow *window = bs_ui_message_window(head, text, has_warnings);
    if (!window.visible) [window center];
    [NSApp activate];
    [window makeKeyAndOrderFront:nil];
    [window makeFirstResponder:message_window.text];
  });
}

// MARK: Floating displays

static NSPanel *floating_panel(void) {
  NSWindowStyleMask style = NSWindowStyleMaskNonactivatingPanel | NSWindowStyleMaskBorderless | NSWindowStyleMaskHUDWindow | NSWindowStyleMaskUtilityWindow;
  NSPanel *panel = [[NSPanel alloc] initWithContentRect:NSZeroRect styleMask:style backing:NSBackingStoreBuffered defer:NO];
  panel.level = NSFloatingWindowLevel;
  panel.collectionBehavior = NSWindowCollectionBehaviorCanJoinAllSpaces | NSWindowCollectionBehaviorFullScreenAuxiliary;
  panel.releasedWhenClosed = NO;
  panel.hidesOnDeactivate = NO;
  panel.hasShadow = YES;
  panel.backgroundColor = NSColor.clearColor;
  return panel;
}

static NSSize main_screen_size(void) {
  for (NSScreen *screen in NSScreen.screens) {
    if (NSEqualPoints(screen.frame.origin, NSZeroPoint)) return screen.frame.size;
  }
  return NSScreen.screens.count ? NSScreen.screens[0].frame.size : NSMakeSize(1920, 1080);
}

static void draw_centered(NSString *text, NSDictionary *attributes, NSRect rect) {
  NSSize size = [text sizeWithAttributes:attributes];
  [text drawAtPoint:NSMakePoint(NSMidX(rect) - size.width / 2, NSMidY(rect) - size.height / 2) withAttributes:attributes];
}

static void draw_symbol(NSString *name, CGFloat size, NSColor *color, NSRect rect) {
  NSImage *image = [[NSImage imageWithSystemSymbolName:name accessibilityDescription:nil]
      imageWithSymbolConfiguration:[NSImageSymbolConfiguration configurationWithPointSize:size weight:NSFontWeightRegular]];
  NSPoint at = NSMakePoint(NSMidX(rect) - image.size.width / 2, NSMidY(rect) - image.size.height / 2);
  CGContextRef context = NSGraphicsContext.currentContext.CGContext;
  // The layer limits the colouring to the symbol.
  CGContextBeginTransparencyLayer(context, NULL);
  [image drawAtPoint:at fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:1];
  [color set];
  NSRectFillUsingOperation(rect, NSCompositingOperationSourceIn);
  CGContextEndTransparencyLayer(context);
}

NSString *bs_ui_volume_symbol(double level) {
  if (level >= 0 && level < 0.01) return @"speaker.slash.fill";
  if (level >= 0.01 && level < 0.25) return @"speaker.fill";
  if (level >= 0.25 && level < 0.5) return @"speaker.1.fill";
  if (level >= 0.5 && level < 0.75) return @"speaker.2.fill";
  return @"speaker.3.fill";
}

static const NSSize kVolumeBar = {44, 200}, kVolumePanel = {50, 206};

@interface BSVolumeView : NSView
@property double level;
@end
@implementation BSVolumeView
- (void)drawRect:(__unused NSRect)dirty {
  BOOL dark = is_dark(self);
  NSColor *bar = dark ? NSColor.whiteColor : NSColor.blackColor, *ink = dark ? NSColor.blackColor : NSColor.whiteColor;
  NSRect rect = NSInsetRect(self.bounds, (NSWidth(self.bounds) - kVolumeBar.width) / 2, (NSHeight(self.bounds) - kVolumeBar.height) / 2);
  [[NSBezierPath bezierPathWithRoundedRect:rect xRadius:12 yRadius:12] addClip];
  [[NSColor.systemGrayColor colorWithAlphaComponent:0.8] set];
  NSRectFillUsingOperation(rect, NSCompositingOperationSourceOver);
  [bar set];
  NSRectFill(NSMakeRect(NSMinX(rect), NSMinY(rect), NSWidth(rect), NSHeight(rect) * _level));
  NSRect icon = NSMakeRect(NSMinX(rect), NSMinY(rect) + 10, NSWidth(rect), 30);
  draw_symbol(bs_ui_volume_symbol(_level), 13, ink, icon);
  NSDictionary *style = @{NSFontAttributeName : [NSFont systemFontOfSize:12 weight:NSFontWeightBold], NSForegroundColorAttributeName : ink};
  draw_centered([NSString stringWithFormat:@"%d%%", (int)(_level * 100)], style, NSOffsetRect(icon, 0, 30));
}
@end

NSView *bs_ui_volume_view(double level) {
  BSVolumeView *view = [[BSVolumeView alloc] initWithFrame:NSMakeRect(0, 0, kVolumePanel.width, kVolumePanel.height)];
  view.level = level;
  return view;
}

void bs_ui_show_volume(double level, bool muted) {
  bs_ui_on_main(^{
    static NSPanel *panel;
    static NSTimer *timer;
    if (!panel) panel = floating_panel();
    [timer invalidate];
    panel.contentView = bs_ui_volume_view(muted ? 0 : level);
    NSSize screen = main_screen_size();
    [panel setFrame:NSMakeRect(screen.width - kVolumePanel.width - 20, (screen.height - kVolumePanel.height) / 2, kVolumePanel.width, kVolumePanel.height)
            display:YES];
    [panel orderFrontRegardless];
    timer = [NSTimer timerWithTimeInterval:2 repeats:NO block:^(__unused NSTimer *t) { [panel close]; }];
    [NSRunLoop.mainRunLoop addTimer:timer forMode:NSRunLoopCommonModes];
  });
}

// MARK: Secure input

pid_t bs_ui_secure_input_owner(NSArray *sessions) {
  for (NSDictionary *session in sessions) {
    if (![session[(__bridge NSString *)kCGSessionOnConsoleKey] isEqual:@YES]) continue;
    NSNumber *pid = session[@"kCGSSessionSecureInputPID"];
    return [pid isKindOfClass:NSNumber.class] && pid.longLongValue > 0 && pid.longLongValue <= INT32_MAX ? pid.intValue : 0;
  }
  return 0;
}

static NSArray *console_sessions(void) {
  io_registry_entry_t root = IORegistryGetRootEntry(kIOMainPortDefault);
  if (root == MACH_PORT_NULL) return @[];
  id sessions = CFBridgingRelease(IORegistryEntryCreateCFProperty(root, CFSTR("IOConsoleUsers"), kCFAllocatorDefault, 0));
  IOObjectRelease(root);
  return [sessions isKindOfClass:NSArray.class] ? sessions : @[];
}

static NSString *process_name(pid_t pid) {
  char name[MAXPATHLEN] = "";
  return proc_name(pid, name, sizeof name) > 0 ? @(name) : nil;
}

static NSString *secure_input_owner_text(void) {
  pid_t pid = bs_ui_secure_input_owner(console_sessions());
  if (!pid) return @"Unknown app";
  NSString *name = [NSRunningApplication runningApplicationWithProcessIdentifier:pid].localizedName ?: process_name(pid);
  return name ? [NSString stringWithFormat:@"%@, PID: %d", name, pid] : [NSString stringWithFormat:@"PID: %d", pid];
}

static const NSSize kBadge = {50, 50}, kExplanation = {440, 145};

static void place_secure_panel(NSWindow *panel, NSSize size) {
  [panel setFrame:NSMakeRect(main_screen_size().width - size.width - 20, 20, size.width, size.height) display:YES];
}

@interface BSSecureInputView : NSView
@property(copy) NSString *owner;
@end
@implementation BSSecureInputView
- (BOOL)acceptsFirstMouse:(__unused NSEvent *)event {
  return YES;
}

- (void)mouseDown:(__unused NSEvent *)event {
  if (_owner && !IsSecureEventInputEnabled()) {
    [self.window close];
    return;
  }
  self.owner = _owner ? nil : secure_input_owner_text();
  place_secure_panel(self.window, _owner ? kExplanation : kBadge);
  self.needsDisplay = YES;
}

- (void)drawRect:(__unused NSRect)dirty {
  NSColor *ink = is_dark(self) ? NSColor.blackColor : NSColor.whiteColor;
  [[NSColor.systemGrayColor colorWithAlphaComponent:_owner ? 1 : 0.8] set];
  [[NSBezierPath bezierPathWithRoundedRect:self.bounds xRadius:12 yRadius:12] fill];
  if (_owner) [self drawExplanation:ink];
  else draw_symbol(@"lock.shield.fill", 30, ink, self.bounds);
}

static NSMutableAttributedString *with_bold_name(NSString *plain, NSColor *ink) {
  CGFloat size = [NSFont preferredFontForTextStyle:NSFontTextStyleTitle3 options:@{}].pointSize;
  NSMutableAttributedString *text = [[NSMutableAttributedString alloc]
      initWithString:plain
          attributes:@{NSFontAttributeName : [NSFont systemFontOfSize:size], NSForegroundColorAttributeName : ink}];
  NSRange rest = NSMakeRange(0, plain.length), found;
  while ((found = [plain rangeOfString:@"Secure Input" options:0 range:rest]).location != NSNotFound) {
    [text addAttribute:NSFontAttributeName value:[NSFont boldSystemFontOfSize:size] range:found];
    rest = NSMakeRange(NSMaxRange(found), plain.length - NSMaxRange(found));
  }
  return text;
}

- (void)drawExplanation:(NSColor *)ink {
  NSAttributedString *why = with_bold_name(
      BS_APP_NAME " cannot respond to keyboard shortcuts while Secure Input is active. Secure Input is a macOS security "
                  "feature that prevents applications from reading keyboard events.", ink);
  NSMutableAttributedString *who = with_bold_name([@"Secure Input is activated by: " stringByAppendingString:_owner], ink);
  NSMutableParagraphStyle *one_line = [NSMutableParagraphStyle new];
  one_line.lineBreakMode = NSLineBreakByTruncatingMiddle;
  [who addAttribute:NSParagraphStyleAttributeName value:one_line range:NSMakeRange(0, who.length)];
  NSRect rect = NSInsetRect(self.bounds, 10, 10);
  CGFloat line = ceil(who.size.height);
  [who drawInRect:NSMakeRect(NSMinX(rect), NSMinY(rect), NSWidth(rect), line)];
  [why drawInRect:NSMakeRect(NSMinX(rect), NSMinY(rect) + line + 6, NSWidth(rect), NSHeight(rect) - line - 6)];
}
@end

NSView *bs_ui_secure_input_view(void) {
  return [[BSSecureInputView alloc] initWithFrame:NSMakeRect(0, 0, kBadge.width, kBadge.height)];
}

void bs_ui_show_secure_input(bool on) {
  bs_ui_on_main(^{
    static NSPanel *panel;
    if (on == (panel != nil && panel.visible)) return;
    if (!on) {
      [panel close];
      return;
    }
    if (!panel) panel = floating_panel();
    panel.contentView = bs_ui_secure_input_view();
    place_secure_panel(panel, kBadge);
    [panel orderFrontRegardless];
  });
}
