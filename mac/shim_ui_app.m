// What the app needs from macOS around its windows: arguments, the Accessibility permission, the
// question after a crash, start at login and opening files.
#import "shim_ui.h"
#import <ServiceManagement/ServiceManagement.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

BS_LINK(ApplicationServices);
BS_LINK(ServiceManagement);
BS_LINK(UniformTypeIdentifiers);

// MARK: Arguments

static NSData *arguments;

void bs_app_set_args(int argc, char *const *argv) {
  NSMutableData *all = [NSMutableData new];
  for (int i = 0; i < argc; i++) [all appendBytes:argv[i] length:strlen(argv[i]) + 1];
  arguments = all;
}

size_t bs_app_args(uint8_t *out, size_t cap) {
  if (cap) [arguments getBytes:out length:MIN(cap, arguments.length)];
  return arguments.length;
}

// MARK: The file for a crash

static NSData *crash_text;
static NSString *crash_path;

static NSObject *crash_lock(void) {
  static NSObject *lock;
  static dispatch_once_t once;
  dispatch_once(&once, ^{ lock = [NSObject new]; });
  return lock;
}

void bs_app_write_file_on_crash(const uint8_t *path, size_t path_len, const uint8_t *text, size_t text_len) {
  @synchronized(crash_lock()) {
    crash_path = [[NSString alloc] initWithBytes:path length:path_len encoding:NSUTF8StringEncoding];
    crash_text = [NSData dataWithBytes:text length:text_len];
  }
}

void bs_app_save_crash_file(void) {
  @synchronized(crash_lock()) {
    if (crash_path.length) [crash_text writeToFile:crash_path atomically:YES];
  }
}

// MARK: Waits of the core

// Guards the two flags and the answers of `ask`.
static NSCondition *gate(void) {
  static NSCondition *condition;
  static dispatch_once_t once;
  dispatch_once(&once, ^{ condition = [NSCondition new]; });
  return condition;
}
static BOOL waits_cancelled, prompt_requested;

void bs_app_cancel_waits(void) {
  [gate() lock];
  waits_cancelled = YES;
  [gate() broadcast];
  [gate() unlock];
}

void bs_app_request_permission_prompt(void) {
  [gate() lock];
  prompt_requested = YES;
  [gate() broadcast];
  [gate() unlock];
}

// Shows an alert and waits until the user picks its first button (true) or another one.
static bool ask(NSAlert * (^make)(void)) {
  __block BOOL answered = NO, yes = NO;
  bs_ui_on_main(^{
    [gate() lock];
    BOOL cancelled = waits_cancelled;
    [gate() unlock];
    if (cancelled) return;
    [NSApp activate];
    BOOL first = [make() runModal] == NSAlertFirstButtonReturn;
    [gate() lock];
    answered = YES;
    yes = first;
    [gate() broadcast];
    [gate() unlock];
  });
  [gate() lock];
  while (!answered && !waits_cancelled) [gate() wait];
  bool result = yes && !waits_cancelled;
  [gate() unlock];
  return result;
}

static NSAlert *alert(NSString *message, NSString *details, NSString *first, NSString *second) {
  NSAlert *a = [NSAlert new];
  a.messageText = message;
  a.informativeText = details;
  [a addButtonWithTitle:first];
  if (second) [a addButtonWithTitle:second];
  return a;
}

bool bs_ui_ask_to_restore(void) {
  return ask(^{
    return alert(BS_APP_NAME " crashed. Restore the window layout from before the crash?",
                 @"If the crash was caused by the layout, restoring it may cause the crash again.", @"Restore", @"Don't Restore");
  });
}

void bs_app_show_error(const uint8_t *text, size_t len) {
  if (isatty(STDERR_FILENO)) return;
  NSString *details = [[NSString alloc] initWithBytes:text length:len encoding:NSUTF8StringEncoding];
  ask(^{ return alert(BS_APP_NAME " can't start", details ?: @"", @"Quit", nil); });
}

// MARK: Accessibility permission

// The constants of macOS 27.3 are looked up while running, because older SDKs lack them.
API_AVAILABLE(macos(27.3)) static NSString *new_constant(CFStringRef name) {
  CFBundleRef bundle = CFBundleGetBundleWithIdentifier(CFSTR("com.apple.ApplicationServices"));
  CFStringRef *address = bundle ? CFBundleGetDataPointerForName(bundle, name) : NULL;
  return address ? (__bridge NSString *)*address : nil;
}

static BOOL is_trusted(BOOL prompt) {
  NSMutableDictionary *options = [@{(__bridge NSString *)kAXTrustedCheckOptionPrompt : @(prompt)} mutableCopy];
  if (@available(macOS 27.3, *)) {
    NSString *key = new_constant(CFSTR("kAXTrustedCheckOptionTargetBundleIdentifier"));
    NSString *value = new_constant(CFSTR("kAXTrustedCheckTargetAllApplications"));
    if (key && value) options[key] = value;
  }
  return AXIsProcessTrustedWithOptions((__bridge CFDictionaryRef)options);
}

// macOS doesn't do this for us when the app's signature changes.
static void reset_accessibility(void) {
  NSTask *task = [NSTask launchedTaskWithExecutableURL:[NSURL fileURLWithPath:@"/usr/bin/tccutil"]
                                             arguments:@[ @"reset", @"Accessibility", BS_APP_ID ]
                                                 error:nil
                                    terminationHandler:nil];
  [task waitUntilExit];
}

// macOS 27.3 doesn't show the prompt itself anymore.
API_AVAILABLE(macos(27.3)) static void explain_permission(void) {
  bool open = ask(^{
    return alert(BS_APP_NAME " needs macOS permission to move windows.",
                 @"Please add '" BS_APP_NAME "' to the list in 'System & App Protection Override'.\n\nNOTE: " BS_APP_NAME
                  " will effectively be able to control the computer on your behalf. macOS will rightfully scream at you that "
                  "it's a powerful permission.\n\n" BS_APP_NAME " doesn't read your personal data. " BS_APP_NAME
                  " doesn't even have access to the internet. But it's up to you to decide whether you trust " BS_APP_NAME ".",
                 @"Open 'System Settings'", @"Close");
  });
  if (!open) return;
  NSURL *settings = [NSURL URLWithString:@"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"];
  bs_ui_on_main(^{ [NSWorkspace.sharedWorkspace openURL:settings]; });
}

// Waits a second, or until the menu asks for the prompt. Returns whether it did.
static BOOL wait_for_prompt_request(void) {
  NSDate *limit = [NSDate dateWithTimeIntervalSinceNow:1];
  while (!prompt_requested && !waits_cancelled && [gate() waitUntilDate:limit]) {}
  return prompt_requested;
}

bool bs_app_wait_for_accessibility(void) {
  bs_ui_on_main(^{ bs_ui_show_status_item(); });
  BOOL prompt = YES;
  while (!is_trusted(prompt)) {
    if (prompt) {
      reset_accessibility();
      if (@available(macOS 27.3, *)) explain_permission();
    }
    [gate() lock];
    prompt_requested = NO;
    prompt = wait_for_prompt_request();
    BOOL cancelled = waits_cancelled;
    [gate() unlock];
    if (cancelled) return false;
  }
  bs_ui_on_main(^{ bs_ui_set_permission(BSPermissionGranted); });
  return true;
}

// MARK: Apps and files

bool bs_app_is_running(const uint8_t *bundle_id, size_t len) {
  NSString *wanted = [[NSString alloc] initWithBytes:bundle_id length:len encoding:NSUTF8StringEncoding];
  if (!wanted.length) return false;
  for (NSRunningApplication *app in [NSRunningApplication runningApplicationsWithBundleIdentifier:wanted]) {
    if (app.processIdentifier != getpid() && !app.terminated) return true;
  }
  return false;
}

static BOOL is_app_bundle(void) {
  return [NSBundle.mainBundle.bundleURL.pathExtension isEqual:@"app"];
}

void bs_app_restart(void) {
  if (is_app_bundle()) {
    // `open` merely activates the app if it's still running, so wait for this process to exit first.
    NSString *script = @"while /bin/kill -0 \"$0\" 2> /dev/null; do /bin/sleep 0.1; done; exec /usr/bin/open \"$1\"";
    [NSTask launchedTaskWithExecutableURL:[NSURL fileURLWithPath:@"/bin/sh"]
                                arguments:@[ @"-c", script, @(getpid()).stringValue, NSBundle.mainBundle.bundlePath ]
                                    error:nil
                       terminationHandler:nil];
  }
  [NSApp terminate:nil];
}

void bs_ui_set_start_at_login(bool on) {
  bs_ui_on_main(^{
    if (!on) {
      [SMAppService.mainAppService unregisterAndReturnError:nil];
    } else if (is_app_bundle()) {
      [SMAppService.mainAppService registerAndReturnError:nil];
    } else {
      NSLog(@"'start-at-login = true' has no effect outside of " BS_APP_NAME ".app");
    }
  });
}

// Xcode is too heavy to open plain text files.
static NSURL *unless_xcode(NSURL *app) {
  BOOL usable = app && ![app.lastPathComponent isEqual:@"Xcode.app"];
  return usable ? app : [NSURL fileURLWithPath:@"/System/Applications/TextEdit.app"];
}

NSURL *bs_ui_editor_for(NSURL *file) {
  return unless_xcode([NSWorkspace.sharedWorkspace URLForApplicationToOpenURL:file]);
}

NSURL *bs_ui_config_editor(void) {
  UTType *toml = [UTType typeWithFilenameExtension:@"toml"];
  return unless_xcode(toml ? [NSWorkspace.sharedWorkspace URLForApplicationToOpenContentType:toml] : nil);
}

void bs_ui_open_in_editor(const uint8_t *path, size_t len) {
  NSString *text = [[NSString alloc] initWithBytes:path length:len encoding:NSUTF8StringEncoding];
  if (!text.length) return;
  NSURL *file = [NSURL fileURLWithPath:text];
  bs_ui_on_main(^{
    [NSWorkspace.sharedWorkspace openURLs:@[ file ]
                     withApplicationAtURL:bs_ui_editor_for(file)
                            configuration:[NSWorkspaceOpenConfiguration configuration]
                        completionHandler:nil];
  });
}
