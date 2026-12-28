// Tells the user about a crash the way upstream does: with a text file in Console. It is a file of
// its own so that the host's test can replace it.
#import "shim_ui.h"

void bs_app_report_crash(NSString *text) {
  NSURL *dir = [NSURL fileURLWithPath:@"/tmp/" BS_APP_ID isDirectory:YES];
  [NSFileManager.defaultManager createDirectoryAtURL:dir withIntermediateDirectories:YES attributes:nil error:nil];
  NSURL *file = [dir URLByAppendingPathComponent:@"bloodspace-runtime-error.txt"];
  NSString *report = [NSString stringWithFormat:@"##### " BS_APP_NAME " Runtime Error #####\n\n%@\n", text];
  if (![report writeToURL:file atomically:YES encoding:NSUTF8StringEncoding error:nil]) return;
  // Not through NSWorkspace: this process exits before its answer comes.
  [NSTask launchedTaskWithExecutableURL:[NSURL fileURLWithPath:@"/usr/bin/open"]
                              arguments:@[ @"-a", @"/System/Applications/Utilities/Console.app", file.path ]
                                  error:nil
                     terminationHandler:nil];
}
