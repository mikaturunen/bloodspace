// Replaces shim_ui_crash.m, which opens Console.
#import "../shim_ui.h"

void bs_app_report_crash(NSString *text) {
  fprintf(stderr, "host: crash report: %s\n", [text componentsSeparatedByString:@"\n"][0].UTF8String);
}
