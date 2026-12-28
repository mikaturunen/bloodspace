// Watches the config file. Many editors write a new file and rename it over the old one, so the
// watch moves on to whatever file has the path now.
#include "shim_ax.h"
#import <Foundation/Foundation.h>
#include <fcntl.h>
#include <unistd.h>

BS_LINK(Foundation);

static const int64_t quiet = 200 * (int64_t)NSEC_PER_MSEC;
static const int64_t retry = 500 * (int64_t)NSEC_PER_MSEC;

// Only used on `queue`.
static NSString *path;
static dispatch_source_t source;
static uint64_t last_change, last_watch;

static dispatch_queue_t queue(void) {
  static dispatch_queue_t q;
  static dispatch_once_t once;
  dispatch_once(&once, ^{ q = dispatch_queue_create("bloodspace.watch", DISPATCH_QUEUE_SERIAL); });
  return q;
}

static void note_change(void) {
  uint64_t change = ++last_change;
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW, quiet), queue(), ^{
    if (change == last_change) bs_post(BS_FILE_CHANGED, 0, 0, NULL);
  });
}

static void stop(void) {
  if (source) dispatch_source_cancel(source);
  source = nil;
}

static void on_event(unsigned long what);

static bool open_file(void) {
  int fd = open(path.fileSystemRepresentation, O_EVTONLY | O_CLOEXEC);
  if (fd < 0) return false;
  const unsigned long mask =
    DISPATCH_VNODE_WRITE | DISPATCH_VNODE_DELETE | DISPATCH_VNODE_RENAME | DISPATCH_VNODE_REVOKE;
  dispatch_source_t s = dispatch_source_create(DISPATCH_SOURCE_TYPE_VNODE, (uintptr_t)fd, mask, queue());
  __weak dispatch_source_t weak = s;
  dispatch_source_set_event_handler(s, ^{
    dispatch_source_t mine = weak;
    if (mine && mine == source) on_event(dispatch_source_get_data(mine));
  });
  dispatch_source_set_cancel_handler(s, ^{ close(fd); });
  dispatch_activate(s);
  source = s;
  return true;
}

// Some editors delete the file and write it again. Until then there is nothing to watch.
static void look_later(void) {
  uint64_t watch = last_watch;
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW, retry), queue(), ^{
    if (watch != last_watch) return;
    if (open_file()) note_change();
    else look_later();
  });
}

static void on_event(unsigned long what) {
  note_change();
  if (what == DISPATCH_VNODE_WRITE) return;
  stop();
  if (!open_file()) look_later();
}

void bs_watch_file(const uint8_t *bytes, size_t len) {
  NSString *new_path = len > 0 ? [[NSString alloc] initWithBytes:bytes length:len encoding:NSUTF8StringEncoding] : nil;
  dispatch_async(queue(), ^{
    stop();
    last_change++;
    last_watch++;
    path = new_path;
    if (path && !open_file()) look_later();
  });
}
