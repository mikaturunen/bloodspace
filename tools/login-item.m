// Removes "Open at Login" of Bloodspace.app. macOS lets only code inside the app's bundle do that, so
// the uninstaller runs this from there before it deletes the app. It is a program of its own because
// Bloodspace itself must not start, and an older version would ignore an unknown argument.
#import <ServiceManagement/ServiceManagement.h>

int main(void) {
  @autoreleasepool {
    SMAppService *item = SMAppService.mainAppService;
    if (item.status == SMAppServiceStatusNotRegistered || item.status == SMAppServiceStatusNotFound) return 0;
    NSError *error;
    if ([item unregisterAndReturnError:&error]) return 0;
    fprintf(stderr, "%s\n", error.localizedDescription.UTF8String);
    return 1;
  }
}
