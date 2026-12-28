// The host of the Blood core. AppKit needs the main thread, so the core runs on a thread of its own.
// A trap in the core only ends its call, so the host can still bring the windows back.
#import "shim_ui.h"
#include <pthread.h>
#include <signal.h>

// From the header that `blood build --emit-header` writes.
extern int32_t bs_core_run(void);
extern int32_t blood_last_trap_code(void);
extern const char *blood_last_trap_msg(void);

// How long quitting waits for the core, in seconds.
#ifndef BS_QUIT_LIMIT
#define BS_QUIT_LIMIT 10
#endif
#define BS_RESTORE_LIMIT_MS 3000

// Deep window trees recurse, and a thread gets only 512 KB by default.
#define BS_CORE_STACK (8u << 20)

// Every way to quit comes through `terminate:`: the menu, SIGTERM, SIGINT and logout. While it waits for
// the core, another call would make AppKit exit at once and leave the windows as they are.
@interface BSApplication : NSApplication
@end
@implementation BSApplication {
  BOOL _terminating;
}
- (void)terminate:(id)sender {
  if (_terminating) return;
  _terminating = YES;
  [super terminate:sender];
}
@end

@interface BSHost : NSObject <NSApplicationDelegate>
@end
@implementation BSHost {
  BOOL _quitting;
}

- (NSApplicationTerminateReply)applicationShouldTerminate:(__unused NSApplication *)app {
  _quitting = YES;
  bs_app_cancel_waits();
  bs_post(BS_QUIT, 0, 0, NULL);
  NSTimer *limit = [NSTimer timerWithTimeInterval:BS_QUIT_LIMIT repeats:NO block:^(__unused NSTimer *timer) {
    NSLog(@"The core didn't quit in time");
    bs_ax_restore_all(BS_RESTORE_LIMIT_MS);
    [NSApp replyToApplicationShouldTerminate:YES];
  }];
  [NSRunLoop.mainRunLoop addTimer:limit forMode:NSRunLoopCommonModes];
  return NSTerminateLater;
}

- (void)coreReturned:(int32_t)status {
  // Logout waits for the reply. AppKit then exits with status 0.
  if (_quitting && status == 0) [NSApp replyToApplicationShouldTerminate:YES];
  else exit(status);
}
@end

static NSString *trap_report(int32_t code) {
  const char *message = blood_last_trap_msg();
  return [NSString stringWithFormat:@"Message: %s\nTrap code: %d\nVersion: %@\nGit hash: %@\nDate: %@\nmacOS version: %@",
                                    message ? message : "", code,
                                    [NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"],
                                    [NSBundle.mainBundle objectForInfoDictionaryKey:@"BloodspaceGitHash"], NSDate.date,
                                    NSProcessInfo.processInfo.operatingSystemVersionString];
}

static void *run_core(void *host) {
  @autoreleasepool {
    int32_t status = bs_core_run();
    int32_t trap = blood_last_trap_code();
    if (trap != 0) {
      NSString *report = trap_report(trap);
      bs_ax_restore_all(BS_RESTORE_LIMIT_MS);
      bs_app_save_crash_file();
      NSLog(@"The core trapped. %@", report);
      bs_app_report_crash(report);
      // The core left its state as it was, so nothing of it may run anymore, not even exit handlers.
      _exit(EXIT_FAILURE);
    }
    BSHost *delegate = (__bridge BSHost *)host;
    bs_ui_on_main(^{ [delegate coreReturned:status]; });
  }
  return NULL;
}

static void ignore_signal(__unused int sig) {}

// The handler does nothing, because a dispatch source sees the signal. SIG_IGN would do too, but
// child processes inherit that and then can't be stopped.
static void replace_default_action(int sig) {
  struct sigaction action = {.sa_handler = ignore_signal, .sa_flags = SA_RESTART};
  sigaction(sig, &action, NULL);
}

static void quit_on(int sig) {
  static NSMutableArray *sources;
  if (!sources) sources = [NSMutableArray new];
  replace_default_action(sig);
  // Not the main queue: it stands still while an alert is open.
  dispatch_source_t source = dispatch_source_create(DISPATCH_SOURCE_TYPE_SIGNAL, (uintptr_t)sig, 0, dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0));
  dispatch_source_set_event_handler(source, ^{
    bs_ui_on_main(^{ [NSApp terminate:nil]; });
  });
  dispatch_resume(source);
  [sources addObject:source];
}

static void start_core(BSHost *host) {
  pthread_t thread;
  pthread_attr_t attributes;
  pthread_attr_init(&attributes);
  pthread_attr_setstacksize(&attributes, BS_CORE_STACK);
  pthread_attr_setdetachstate(&attributes, PTHREAD_CREATE_DETACHED);
  int error = pthread_create(&thread, &attributes, run_core, (__bridge void *)host);
  pthread_attr_destroy(&attributes);
  if (error) {
    fprintf(stderr, "Can't start the core: %s\n", strerror(error));
    exit(EXIT_FAILURE);
  }
}

int main(int argc, char **argv) {
  @autoreleasepool {
    // A client that hangs up must not end the app.
    replace_default_action(SIGPIPE);
    bs_app_set_args(argc, argv);
    NSApplication *app = BSApplication.sharedApplication;
    app.activationPolicy = NSApplicationActivationPolicyAccessory;
    app.mainMenu = bs_ui_main_menu();
    static BSHost *host;
    host = [BSHost new];
    app.delegate = host;
    quit_on(SIGTERM);
    quit_on(SIGINT);
    start_core(host);
    [app run];
  }
  return 0;
}
