// Stands in for shim_ax.m: keeps the posted events for the tests.
#import "../shim_ui.h"
#include "stubs.h"

static NSMutableArray<NSString *> *events;

static NSCondition *lock(void) {
  static NSCondition *condition;
  static dispatch_once_t once;
  dispatch_once(&once, ^{
    condition = [NSCondition new];
    events = [NSMutableArray new];
  });
  return condition;
}

void bs_post(int32_t kind, int64_t a, int64_t b, const char *text) {
  NSString *event = [NSString stringWithFormat:@"%d %lld %lld %s", kind, a, b, text ? text : "-"];
  [lock() lock];
  [events addObject:event];
  [lock() signal];
  [lock() unlock];
}

size_t bs_test_next_event(uint8_t *out, size_t cap) {
  [lock() lock];
  while (!events.count) [lock() wait];
  NSData *event = [events[0] dataUsingEncoding:NSUTF8StringEncoding];
  [events removeObjectAtIndex:0];
  [lock() unlock];
  size_t len = MIN(cap, event.length);
  [event getBytes:out length:len];
  return len;
}

NSArray<NSString *> *bs_test_take_events(void) {
  [lock() lock];
  NSArray *taken = [events copy];
  [events removeAllObjects];
  [lock() unlock];
  return taken;
}

void bs_test_log(const uint8_t *text, size_t len) {
  fprintf(stderr, "core: %.*s\n", (int)len, (const char *)text);
}

void bs_ax_restore_all(uint32_t timeout_ms) {
  fprintf(stderr, "host: restore all windows within %u ms\n", timeout_ms);
}
