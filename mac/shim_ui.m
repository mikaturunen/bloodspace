// The menu bar item and its menu. The menu only posts events; the core decides what they do.
#import "shim_ui.h"

BS_LINK(AppKit);

void bs_ui_on_main(dispatch_block_t block) {
  CFRunLoopPerformBlock(CFRunLoopGetMain(), kCFRunLoopCommonModes, block);
  CFRunLoopWakeUp(CFRunLoopGetMain());
}

@implementation BSTrayItem
@end
@implementation BSTrayWorkspace
@end

static NSArray *objects_from(NSArray<NSDictionary *> *dicts, Class type) {
  NSMutableArray *objects = [NSMutableArray new];
  for (NSDictionary *dict in dicts) {
    id object = [type new];
    [object setValuesForKeysWithDictionary:dict];
    [objects addObject:object];
  }
  return objects;
}

@implementation BSModel
- (instancetype)init {
  if ((self = [super init])) {
    _text = @"";
    _items = @[];
    _workspaces = @[];
    _enabled = YES;
  }
  return self;
}

- (BOOL)updateFromJSON:(NSData *)json {
  NSDictionary *tray = [NSJSONSerialization JSONObjectWithData:json options:0 error:nil];
  if (![tray isKindOfClass:NSDictionary.class]) return NO;
  self.text = tray[@"text"];
  self.items = objects_from(tray[@"items"], BSTrayItem.class);
  self.enabled = [tray[@"enabled"] boolValue];
  self.workspaces = objects_from(tray[@"workspaces"], BSTrayWorkspace.class);
  self.config_has_warnings = [tray[@"config_has_warnings"] boolValue];
  return YES;
}
@end

void bs_ui_post_menu(int32_t action, bool warnings_as_errors, NSString *workspace) {
  bs_post(BS_MENU, action, warnings_as_errors, workspace.UTF8String);
}

static NSString *bundle_value(NSString *key, NSString *fallback) {
  return [NSBundle.mainBundle objectForInfoDictionaryKey:key] ?: fallback;
}

static NSString *identification(BOOL whole_hash) {
  NSString *hash = bundle_value(@"BloodspaceGitHash", @"SNAPSHOT");
  if (!whole_hash) hash = [hash substringToIndex:MIN(hash.length, 7u)];
  return [NSString stringWithFormat:@"%@ v%@ %@", BS_APP_NAME, bundle_value(@"CFBundleShortVersionString", @"0.0.0-SNAPSHOT"), hash];
}

@interface BSMenuActions : NSObject <NSMenuDelegate>
@end

static BSMenuActions *actions(void) {
  static BSMenuActions *shared;
  static dispatch_once_t once;
  dispatch_once(&once, ^{ shared = [BSMenuActions new]; });
  return shared;
}

static NSStatusItem *status_item;

BSModel *bs_ui_model(void) {
  static BSModel *model;
  static dispatch_once_t once;
  dispatch_once(&once, ^{ model = [BSModel new]; });
  return model;
}

static NSImage *symbol(NSString *name) {
  return [NSImage imageWithSystemSymbolName:name accessibilityDescription:nil];
}

static NSImage *status_image(BSModel *model) {
  if (model.permission != BSPermissionGranted) return symbol(@"exclamationmark.triangle.fill");
  if (!model.enabled) return symbol(@"pause.circle.fill");
  return bs_ui_label(model, bs_ui_current_style());
}

static void update_status_item(void) {
  BSModel *model = bs_ui_model();
  NSImage *image = status_image(model);
  status_item.button.image = image;
  status_item.button.title = image ? @"" : model.text;
}

static void model_changed(void) {
  update_status_item();
  bs_ui_message_window_update_buttons();
}

@implementation BSMenuActions
- (void)menuNeedsUpdate:(NSMenu *)menu {
  bs_ui_fill_menu(menu, bs_ui_model());
}
- (void)copyVersion:(__unused id)sender {
  [NSPasteboard.generalPasteboard clearContents];
  [NSPasteboard.generalPasteboard setString:identification(YES) forType:NSPasteboardTypeString];
}
- (void)restart:(__unused id)sender {
  bs_app_restart();
}
- (void)showConfigWarnings:(__unused id)sender {
  bs_ui_post_menu(BS_MENU_RELOAD_CONFIG, true, nil);
}
- (void)focusWorkspace:(NSMenuItem *)sender {
  bs_ui_post_menu(BS_MENU_FOCUS_WORKSPACE, false, sender.representedObject);
}
- (void)toggleEnabled:(__unused id)sender {
  bs_ui_post_menu(BS_MENU_TOGGLE_ENABLED, false, nil);
}
- (void)chooseStyle:(NSMenuItem *)sender {
  [NSUserDefaults.standardUserDefaults setObject:sender.representedObject forKey:@"displayStyle"];
  update_status_item();
}
- (void)openConfig:(__unused id)sender {
  bs_ui_post_menu(BS_MENU_OPEN_CONFIG, false, nil);
}
- (void)reloadConfig:(__unused id)sender {
  bs_ui_post_menu(BS_MENU_RELOAD_CONFIG, false, nil);
}
- (void)askForPermission:(__unused id)sender {
  bs_app_request_permission_prompt();
}
@end

static NSMenuItem *add(NSMenu *menu, NSString *title, SEL action, NSString *key) {
  NSMenuItem *item = [menu addItemWithTitle:title action:action keyEquivalent:key];
  item.target = action ? actions() : nil;
  item.enabled = action != NULL;
  return item;
}

static void add_quit(NSMenu *menu) {
  add(menu, @"Quit " BS_APP_NAME, @selector(terminate:), @"q").target = NSApp;
}

static NSMenu *style_menu(BSModel *model) {
  NSDictionary<BSStyle, NSString *> *titles = @{
    BSStyleMonospacedText : @"Monospaced font",
    BSStyleSystemText : @"System font",
    BSStyleSquares : @"Square images",
    BSStyleI3 : @"i3 style grouped",
    BSStyleI3Ordered : @"i3 style ordered",
  };
  NSMenu *menu = [NSMenu new];
  menu.autoenablesItems = NO;
  add(menu, @"Menu bar style (macOS 14 or later):", NULL, @"");
  for (BSStyle style in bs_ui_styles()) {
    NSMenuItem *item = add(menu, [@" -  " stringByAppendingString:titles[style]], @selector(chooseStyle:), @"");
    item.representedObject = style;
    item.image = bs_ui_label(model, style);
    item.state = [style isEqual:bs_ui_current_style()] ? NSControlStateValueOn : NSControlStateValueOff;
  }
  return menu;
}

static void add_workspaces(NSMenu *menu, NSArray<BSTrayWorkspace *> *workspaces) {
  NSFont *font = [NSFont monospacedSystemFontOfSize:[NSFont preferredFontForTextStyle:NSFontTextStyleBody options:@{}].pointSize
                                             weight:NSFontWeightRegular];
  add(menu, @"Workspaces:", NULL, @"");
  for (BSTrayWorkspace *workspace in workspaces) {
    NSString *title = [workspace.name stringByAppendingString:workspace.suffix];
    NSMenuItem *item = add(menu, title, @selector(focusWorkspace:), @"");
    item.attributedTitle = [[NSAttributedString alloc] initWithString:title attributes:@{NSFontAttributeName : font}];
    item.representedObject = workspace.name;
    item.state = workspace.focused ? NSControlStateValueOn : NSControlStateValueOff;
  }
}

static void add_controls(NSMenu *menu, BSModel *model) {
  if (model.accessibility_lost) {
    add(menu, BS_APP_NAME " lost macOS accessibility permission, likely due to an update. Restart...", @selector(restart:), @"")
        .image = symbol(@"exclamationmark.triangle.fill");
    [menu addItem:NSMenuItem.separatorItem];
  }
  if (model.enabled && model.config_has_warnings) {
    add(menu, @"Config contains warnings...", @selector(showConfigWarnings:), @"").image = symbol(@"exclamationmark.triangle.fill");
    [menu addItem:NSMenuItem.separatorItem];
  }
  if (model.enabled) {
    add_workspaces(menu, model.workspaces);
    [menu addItem:NSMenuItem.separatorItem];
  }
  add(menu, model.enabled ? @"Disable" : @"Enable", @selector(toggleEnabled:), @"e");
  NSMenuItem *settings = add(menu, @"Experimental UI Settings (No stability guarantees)", NULL, @"");
  settings.submenu = style_menu(model);
  settings.enabled = YES;
  NSString *editor = bs_ui_config_editor().lastPathComponent;
  add(menu, [NSString stringWithFormat:@"Open config in '%@'", editor], @selector(openConfig:), @",");
  if (model.enabled) add(menu, @"Reload config", @selector(reloadConfig:), @"r");
}

void bs_ui_fill_menu(NSMenu *menu, BSModel *model) {
  [menu removeAllItems];
  menu.autoenablesItems = NO;
  add(menu, identification(NO), NULL, @"");
  add(menu, @"Copy to clipboard", @selector(copyVersion:), @"c");
  [menu addItem:NSMenuItem.separatorItem];
  if (model.permission == BSPermissionGranted) {
    add_controls(menu, model);
  } else {
    add(menu, BS_APP_NAME " needs macOS permission to move windows", @selector(askForPermission:), @"");
    [menu addItem:NSMenuItem.separatorItem];
  }
  add_quit(menu);
}

// Never visible, because the app has no menu bar. It gives the message window its shortcuts.
NSMenu *bs_ui_main_menu(void) {
  NSMenu *app = [NSMenu new], *edit = [[NSMenu alloc] initWithTitle:@"Edit"], *window = [[NSMenu alloc] initWithTitle:@"Window"];
  add_quit(app);
  [edit addItemWithTitle:@"Copy" action:@selector(copy:) keyEquivalent:@"c"];
  [edit addItemWithTitle:@"Select All" action:@selector(selectAll:) keyEquivalent:@"a"];
  [window addItemWithTitle:@"Close" action:@selector(performClose:) keyEquivalent:@"w"];
  NSMenu *main = [NSMenu new];
  for (NSMenu *menu in @[ app, edit, window ]) [main addItemWithTitle:menu.title action:NULL keyEquivalent:@""].submenu = menu;
  return main;
}

void bs_ui_show_status_item(void) {
  if (status_item) return;
  status_item = [NSStatusBar.systemStatusBar statusItemWithLength:NSVariableStatusItemLength];
  status_item.menu = [NSMenu new];
  status_item.menu.delegate = actions();
  update_status_item();
}

void bs_ui_set_permission(BSPermission permission) {
  bs_ui_model().permission = permission;
  model_changed();
}

void bs_ui_set_tray(const uint8_t *json, size_t len) {
  NSData *data = [NSData dataWithBytes:json length:len];
  bs_ui_on_main(^{
    if ([bs_ui_model() updateFromJSON:data]) model_changed();
  });
}

void bs_ui_accessibility_lost(void) {
  bs_ui_on_main(^{
    bs_ui_model().accessibility_lost = YES;
    model_changed();
  });
}
