// Tests of the shim that touch no other app: no accessibility, hotkeys, mouse or volume.
// Run them with mac/test/run.sh.
#include "../shim_ax.h"
#import <Foundation/Foundation.h>
#include <pthread.h>
#include <signal.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <unistd.h>

static int failures;
#define CHECK(x)                                              \
  do {                                                        \
    if (!(x)) {                                               \
      failures++;                                             \
      fprintf(stderr, "  %s:%d: %s\n", __FILE__, __LINE__, #x); \
    }                                                         \
  } while (0)

static double ms_since(uint64_t start) { return (double)(bs_now_ns() - start) / 1e6; }

void bs_ui_accessibility_lost(void) {}  // in shim_ui.m

// ---- The queue ----

typedef struct { int kind; int64_t a, b; char text[256]; } got;

static got next(int64_t timeout_ms) {
  got g = {.kind = -1};
  int64_t len = bs_next(timeout_ms);
  if (len < 0) return g;
  uint8_t wire[512];
  CHECK((size_t)len <= sizeof wire);
  bs_take(wire, sizeof wire);
  memcpy(&g.kind, wire, 4);
  memcpy(&g.a, wire + 4, 8);
  memcpy(&g.b, wire + 12, 8);
  bs_reader r = {wire + 20, (size_t)len - 20, true};
  char *text = bs_get_str(&r);
  CHECK(r.ok && r.left == 0);
  strlcpy(g.text, text ?: "", sizeof g.text);
  free(text);
  return g;
}

static void drain(void) {
  while (next(0).kind >= 0) {}
}

static void test_queue_order(void) {
  drain();
  for (int kind = BS_NOTIFICATION; kind >= BS_QUIT; kind--) bs_post(kind, 1, 2, "x");
  for (int kind = BS_QUIT; kind <= BS_NOTIFICATION; kind++) {
    got g = next(0);
    CHECK(g.kind == kind && g.a == 1 && g.b == 2 && !strcmp(g.text, "x"));
  }
  CHECK(next(0).kind == -1);
  bs_post(-1, 0, 0, NULL);
  bs_post(BS_NOTIFICATION + 1, 0, 0, NULL);
  CHECK(next(0).kind == -1);
}

static void test_queue_coalescing(void) {
  drain();
  for (int i = 0; i < 1000; i++) bs_post(BS_WINDOW_MOVED, 1, 10, NULL);
  bs_post(BS_WINDOW_MOVED, 1, 11, NULL);
  bs_post(BS_WINDOW_MOVED, 1, 10, NULL);  // the last of equal ones stays
  CHECK(next(0).b == 11);
  CHECK(next(0).b == 10);
  CHECK(next(0).kind == -1);
  bs_post(BS_NOTIFICATION, 0, 0, "a");
  bs_post(BS_NOTIFICATION, 0, 0, "b");
  bs_post(BS_NOTIFICATION, 0, 0, "a");
  CHECK(!strcmp(next(0).text, "b"));
  CHECK(!strcmp(next(0).text, "a"));
  CHECK(next(0).kind == -1);
  bs_post(BS_REQUEST, 0, 0, NULL);
  bs_post(BS_REQUEST, 0, 0, NULL);
  bs_post(BS_MENU, 1, 0, NULL);
  bs_post(BS_MENU, 1, 0, NULL);
  for (int i = 0; i < 4; i++) CHECK(next(0).kind >= 0);
  CHECK(next(0).kind == -1);
}

static void test_queue_wait(void) {
  drain();
  uint64_t start = bs_now_ns();
  CHECK(next(50).kind == -1);
  CHECK(ms_since(start) >= 49);
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 20 * (int64_t)NSEC_PER_MSEC), dispatch_get_global_queue(0, 0),
                 ^{ bs_post(BS_REQUEST, 0, 0, NULL); });
  CHECK(next(-1).kind == BS_REQUEST);
}

static void test_hotkeys_follow_their_key(void) {
  drain();
  bs_key a = {1, 2}, b = {2, 2}, c = {3, 0};
  bs_keys_replace((bs_key[]){a, b}, 2);
  bs_key_pressed(a);
  bs_key_pressed(b);
  bs_key_pressed(b);
  bs_key_pressed(c);  // not registered
  bs_keys_replace((bs_key[]){c, b}, 2);
  got g = next(0);
  CHECK(g.kind == BS_KEY_PRESSED && g.a == 1);
  g = next(0);
  CHECK(g.kind == BS_KEY_PRESSED && g.a == 1);
  CHECK(next(0).kind == -1);
  bs_key_pressed(b);
  bs_keys_replace(NULL, 0);
  CHECK(next(0).kind == -1);
}

// ---- Jobs, on a fake back end ----

enum { HUNG = 1000, CLOSED = 2000, SLOW_STEPS = 3000 };  // pids from here on behave like that
static _Atomic bool hold_writes;
static _Atomic int open_ms, hang_ms, step_ms, version, gone_pid, opened, closed, steps_done;
static pthread_mutex_t log_mutex = PTHREAD_MUTEX_INITIALIZER;
static char log_text[8192];

static void note(const char *format, ...) {
  char line[128];
  va_list args;
  va_start(args, format);
  vsnprintf(line, sizeof line, format, args);
  va_end(args);
  pthread_mutex_lock(&log_mutex);
  strlcat(log_text, line, sizeof log_text);
  strlcat(log_text, ";", sizeof log_text);
  pthread_mutex_unlock(&log_mutex);
}

static NSString *take_log(void) {
  pthread_mutex_lock(&log_mutex);
  NSString *s = @(log_text);
  log_text[0] = 0;
  pthread_mutex_unlock(&log_mutex);
  return s;
}

static void wait_for_log(void) {
  for (int i = 0; i < 1000; i++) {
    pthread_mutex_lock(&log_mutex);
    bool empty = !log_text[0];
    pthread_mutex_unlock(&log_mutex);
    if (!empty) return;
    usleep(1000);
  }
}

static void *fake_open(int32_t pid) {
  if (pid / 1000 * 1000 == CLOSED) return NULL;
  usleep((useconds_t)open_ms * 1000);
  opened++;
  int32_t *state = malloc(sizeof *state);
  *state = pid;
  return state;
}
static void fake_close(void *state) {
  closed++;
  free(state);
}
static bool fake_gone(int32_t pid) { return pid == gone_pid; }

static void fake_read(void *state, const bs_request *r, const bs_job *job, bs_buf *reply) {
  int32_t pid = *(int32_t *)state;
  CHECK(pid == r->pid);
  if (pid / 1000 * 1000 == HUNG) usleep((useconds_t)hang_ms * 1000);
  if (pid / 1000 * 1000 == SLOW_STEPS) {
    for (int i = 0; i < 100 && !bs_job_cancelled(job); i++) {
      usleep(5000);
      steps_done++;
    }
  }
  if (r->kind == BS_READ_WINDOWS) {
    bs_found_window w = {.id = (uint32_t)version, .subrole = "s"};
    bs_reply_windows(reply, &w, 1);
  } else if (r->kind == BS_READ_FRAME) {
    note("read");
  } else if (r->kind == BS_READ_COUNT) {
    bs_reply_u64(reply, BS_REPLY_COUNT, r->id);
  }
}

static void fake_write(void *state, const bs_write *w, const bs_job *job) {
  (void)state;
  note("%d:%d:%u:%.0f", w->kind, w->pid, w->id, w->frame.x);
  for (int i = 0; (hold_writes || i < step_ms) && !bs_job_cancelled(job); i++) usleep(1000);
  note(bs_job_cancelled(job) ? "cancelled" : "done");
}

static const bs_backend fake = {fake_open, fake_close, fake_gone, fake_read, fake_write};

enum { MANY = 40 };
static uint8_t kinds[MANY];
static uint64_t values[MANY];

static bool read_many(const bs_request *requests, size_t count, bool cancellable, uint32_t timeout_ms) {
  bs_buf replies[MANY] = {0};
  bool done = bs_jobs_read(requests, replies, count, cancellable, timeout_ms);
  for (size_t i = 0; i < count; i++) {
    CHECK(replies[i].len > 0);
    kinds[i] = replies[i].data[0];
    values[i] = 0;
    if (kinds[i] == BS_REPLY_COUNT) memcpy(&values[i], replies[i].data + 1, 8);
    if (kinds[i] == BS_REPLY_WINDOWS) values[i] = replies[i].data[5];
    bs_buf_free(&replies[i]);
  }
  return done;
}

static bs_request count_of(int32_t pid, uint32_t id) { return (bs_request){.kind = BS_READ_COUNT, .pid = pid, .id = id}; }
static bs_request windows_of(int32_t pid) { return (bs_request){.kind = BS_READ_WINDOWS, .pid = pid}; }

static void test_read_keeps_order(void) {
  bs_request requests[MANY];
  for (uint32_t i = 0; i < MANY; i++) requests[i] = count_of(1 + (int32_t)i % 7, i);
  CHECK(read_many(requests, MANY, false, 5000));
  for (uint32_t i = 0; i < MANY; i++) CHECK(kinds[i] == BS_REPLY_COUNT && values[i] == i);
  CHECK(read_many(requests, 0, false, 5000));
}

static void test_apps_run_at_the_same_time(void) {
  hang_ms = 100;
  bs_request requests[10];
  for (int i = 0; i < 10; i++) requests[i] = count_of(HUNG + i, 5);
  uint64_t start = bs_now_ns();
  CHECK(read_many(requests, 10, false, 5000));
  CHECK(ms_since(start) < 900);
  for (int i = 0; i < 10; i++) CHECK(values[i] == 5);
}

static void test_timeout_only_for_the_hung_app(void) {
  hang_ms = 400;
  bs_request requests[] = {count_of(1, 7), count_of(HUNG, 1), count_of(HUNG, 2), count_of(2, 8)};
  uint64_t start = bs_now_ns();
  CHECK(read_many(requests, 4, true, 100));
  CHECK(ms_since(start) < 300);
  CHECK(values[0] == 7 && kinds[1] == BS_REPLY_TIMEOUT && kinds[2] == BS_REPLY_TIMEOUT && values[3] == 8);
  // The late answers of that read must not show up in this one.
  hang_ms = 0;
  CHECK(read_many(&(bs_request){.kind = BS_READ_COUNT, .pid = HUNG, .id = 3}, 1, false, 5000));
  CHECK(values[0] == 3);
}

static void test_urgent_event_cancels(void) {
  const int urgent[] = {BS_QUIT, BS_REQUEST, BS_KEY_PRESSED, BS_MENU};
  for (int i = 0; i < 4; i++) {
    drain();
    hang_ms = 300;
    int kind = urgent[i];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 20 * (int64_t)NSEC_PER_MSEC), dispatch_get_global_queue(0, 0),
                   ^{ bs_post(kind, 0, 0, NULL); });
    uint64_t start = bs_now_ns();
    bs_request r = count_of(HUNG + 50 + i, 1);
    CHECK(!read_many(&r, 1, true, 5000));
    CHECK(ms_since(start) < 200);
    CHECK(!read_many(&r, 1, true, 5000));  // it still waits
    CHECK(next(0).kind == kind);
  }
  bs_post(BS_LEFT_MOUSE_UP, 0, 0, NULL);
  bs_post(BS_NOTIFICATION, 0, 0, "x");
  bs_request r = count_of(1, 4);
  CHECK(read_many(&r, 1, true, 5000) && values[0] == 4);
  bs_post(BS_QUIT, 0, 0, NULL);
  CHECK(read_many(&r, 1, false, 5000) && values[0] == 4);
  drain();
}

static void test_cancel_stops_a_running_job(void) {
  drain();
  steps_done = 0;
  bs_request r = count_of(SLOW_STEPS, 1);
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 30 * (int64_t)NSEC_PER_MSEC), dispatch_get_global_queue(0, 0),
                 ^{ bs_post(BS_REQUEST, 0, 0, NULL); });
  CHECK(!read_many(&r, 1, true, 5000));
  usleep(50000);
  int then = steps_done;
  usleep(50000);
  CHECK(steps_done == then && then < 60);
  drain();
}

static void test_late_windows_ask_for_another_look(void) {
  drain();
  version = 1;
  hang_ms = 0;
  bs_request r = windows_of(HUNG + 100);
  CHECK(read_many(&r, 1, false, 5000) && values[0] == 1);
  hang_ms = 100;
  CHECK(read_many(&r, 1, false, 20) && kinds[0] == BS_REPLY_TIMEOUT);
  CHECK(next(200).kind == -1);  // nothing new
  version = 2;
  CHECK(read_many(&r, 1, false, 20) && kinds[0] == BS_REPLY_TIMEOUT);
  got g = next(1000);
  CHECK(g.kind == BS_NOTIFICATION && !strcmp(g.text, "BloodspaceLateWindows"));
  CHECK(read_many(&r, 1, false, 5000) && values[0] == 2);
  CHECK(next(50).kind == -1);
  hang_ms = 0;
}

static void test_windows_of_an_app_that_opens_slowly(void) {
  drain();
  version = 1;
  hang_ms = 0;
  open_ms = 100;
  bs_request r = windows_of(601);
  CHECK(read_many(&r, 1, false, 20) && kinds[0] == BS_REPLY_TIMEOUT);
  CHECK(!strcmp(next(1000).text, "BloodspaceLateWindows"));
  open_ms = 0;
  CHECK(read_many(&r, 1, false, 5000) && values[0] == 1);
  CHECK(next(50).kind == -1);
}

static void test_windows_behind_a_slow_write(void) {
  drain();
  version = 1;
  bs_request r = windows_of(602);
  CHECK(read_many(&r, 1, false, 5000) && values[0] == 1);
  hold_writes = true;
  bs_write w = {.kind = BS_WRITE_CLOSE, .pid = 602, .id = 1};
  bs_jobs_write(&w, 0);
  version = 2;
  for (int i = 0; i < 3; i++) CHECK(read_many(&r, 1, false, 20) && kinds[0] == BS_REPLY_TIMEOUT);
  hold_writes = false;
  CHECK(!strcmp(next(1000).text, "BloodspaceLateWindows"));
  CHECK(next(50).kind == -1);  // one answer for the three reads
  take_log();
}

static void test_app_that_is_always_too_slow(void) {
  drain();
  version = 1;
  hang_ms = 60;
  bs_request r = windows_of(HUNG + 101);
  CHECK(read_many(&r, 1, false, 10) && kinds[0] == BS_REPLY_TIMEOUT);
  CHECK(!strcmp(next(1000).text, "BloodspaceLateWindows"));
  CHECK(read_many(&r, 1, false, 10) && kinds[0] == BS_REPLY_WINDOWS && values[0] == 1);
  CHECK(next(200).kind == -1);
  CHECK(read_many(&r, 1, false, 10) && kinds[0] == BS_REPLY_TIMEOUT);  // it counts only once
  hang_ms = 0;
}

static void test_app_that_cannot_be_opened(void) {
  bs_request r[] = {count_of(CLOSED, 1), count_of(CLOSED, 2), windows_of(CLOSED)};
  size_t before = bs_jobs_app_count();
  for (int i = 0; i < 3; i++) {
    CHECK(read_many(r, 3, false, 5000));
    for (int k = 0; k < 3; k++) CHECK(kinds[k] == BS_REPLY_ABSENT);
  }
  CHECK(bs_jobs_app_count() == before);
}

static void test_gone_app_is_dropped(void) {
  bs_request r[] = {count_of(501, 1), count_of(502, 1)};
  CHECK(read_many(r, 2, false, 5000));
  size_t before = bs_jobs_app_count();
  int closed_before = closed;
  gone_pid = 501;
  CHECK(read_many(&r[1], 1, false, 5000));
  gone_pid = 0;
  bs_jobs_forget(502);
  bs_jobs_forget(502);
  CHECK(bs_jobs_app_count() == before - 2);
  for (int i = 0; i < 200 && closed < closed_before + 2; i++) usleep(5000);
  CHECK(closed == closed_before + 2);
}

static bs_write frame(int32_t pid, uint32_t id, double x) {
  return (bs_write){.kind = BS_WRITE_FRAME, .pid = pid, .id = id, .has_position = true, .frame = {x, 0, 0, 0}};
}

static void settle(int32_t pid) {
  bs_write w = frame(pid, 9999, 0);
  bs_jobs_write(&w, 5000);
}

static void open_app(int32_t pid) {
  bs_request r = count_of(pid, 1);
  CHECK(read_many(&r, 1, false, 5000));
  take_log();
}

static void test_one_write_slot_per_window(void) {
  open_app(10);
  hold_writes = true;
  bs_write busy = frame(10, 3, 5), other = frame(10, 2, 7);
  bs_write minimise = {.kind = BS_WRITE_MINIMIZED, .pid = 10, .id = 1, .on = true};
  for (int i = 0; i < 100; i++) {
    bs_write w = frame(10, 1, i);
    bs_jobs_write(&w, 0);
    if (i > 0) continue;
    wait_for_log();             // the first one runs already
    bs_jobs_write(&busy, 0);  // keeps the thread, so all others wait
  }
  bs_jobs_write(&other, 0);
  bs_jobs_write(&minimise, 0);  // takes the place of the last frame of window 1
  hold_writes = false;
  settle(10);
  CHECK([take_log() isEqual:@"0:10:1:0;cancelled;0:10:3:5;done;0:10:2:7;done;2:10:1:0;done;0:10:9999:0;done;"]);
}

// The layout moves a floating window and reads its frame right after.
static void test_reads_see_earlier_writes(void) {
  open_app(17);
  step_ms = 20;
  bs_write one = frame(17, 1, 1), two = frame(17, 2, 2);
  bs_request r = {.kind = BS_READ_FRAME, .pid = 17, .id = 2};
  bs_jobs_write(&one, 0);
  bs_jobs_write(&two, 0);
  CHECK(read_many(&r, 1, false, 5000));
  CHECK([take_log() isEqual:@"0:17:1:1;done;0:17:2:2;done;read;"]);
  step_ms = 0;
}

static void test_close_cancels_the_slot(void) {
  open_app(11);
  step_ms = 20;
  bs_write busy = frame(11, 5, 0), w = frame(11, 1, 1), close = {.kind = BS_WRITE_CLOSE, .pid = 11, .id = 1};
  bs_jobs_write(&busy, 0);
  bs_jobs_write(&w, 0);
  bs_jobs_write(&close, 0);
  settle(11);
  CHECK([take_log() isEqual:@"0:11:5:0;done;3:11:1:0;done;0:11:9999:0;done;"]);
  step_ms = 0;
}

static void test_one_focus_slot_for_all_apps(void) {
  open_app(12);
  open_app(13);
  step_ms = 20;
  bs_write busy = frame(12, 5, 0);
  bs_write a = {.kind = BS_WRITE_FOCUS, .pid = 12, .id = 1}, b = {.kind = BS_WRITE_FOCUS, .pid = 13, .id = 2};
  bs_jobs_write(&busy, 0);
  wait_for_log();
  bs_jobs_write(&a, 0);
  bs_jobs_write(&b, 0);
  settle(12);
  settle(13);
  NSString *log = take_log();
  CHECK(![log containsString:@"4:12"] && [log containsString:@"4:13:2"]);
  bs_jobs_write(&busy, 0);
  bs_jobs_write(&a, 0);
  bs_jobs_cancel_focus();
  settle(12);
  CHECK(![take_log() containsString:@"4:12"]);
  step_ms = 0;
}

static void test_waiting_write(void) {
  open_app(14);
  step_ms = 200;
  bs_write w = frame(14, 1, 3);
  uint64_t start = bs_now_ns();
  bs_jobs_write(&w, 50);  // gives up
  CHECK(ms_since(start) >= 49 && ms_since(start) < 180);
  start = bs_now_ns();
  bs_jobs_write(&(bs_write){.kind = BS_WRITE_FRAME, .pid = 14, .id = 2}, 5000);  // doesn't wait for a stuck app
  CHECK(ms_since(start) < 100);
  step_ms = 0;
  usleep(300000);
  take_log();
  bs_jobs_write(&w, 5000);
  CHECK([take_log() isEqual:@"0:14:1:3;done;"]);
  start = bs_now_ns();
  bs_write unknown = frame(77777, 1, 0);
  bs_jobs_write(&unknown, 5000);
  CHECK(ms_since(start) < 100);
}

static void test_restore_all(void) {
  open_app(15);
  open_app(16);
  step_ms = 20;
  bs_write busy = frame(15, 1, 0), waiting = frame(15, 2, 0);
  bs_jobs_write(&busy, 0);
  wait_for_log();
  bs_jobs_write(&waiting, 0);
  size_t apps = bs_jobs_app_count();
  bs_jobs_restore_all(5000);
  NSString *log = take_log();
  CHECK([log containsString:@"5:15"] && [log containsString:@"5:16"] && ![log containsString:@"0:15:2"]);
  CHECK([log componentsSeparatedByString:@"5:"].count >= apps + 1);
  open_app(HUNG + 200);
  hang_ms = 300;
  bs_request r = count_of(HUNG + 200, 1);
  CHECK(read_many(&r, 1, false, 10));
  uint64_t start = bs_now_ns();
  bs_jobs_restore_all(50);
  CHECK(ms_since(start) < 250);
  hang_ms = 0;
  step_ms = 0;
}

// Everything at once, for the sanitizers.
static void test_storm(void) {
  drain();
  hang_ms = 3;
  step_ms = 1;
  dispatch_apply(4, dispatch_get_global_queue(0, 0), ^(size_t n) {
    for (int i = 0; i < 150; i++) {
      if (n == 0) {
        bs_request r[] = {windows_of(HUNG + 300 + i % 5), count_of(20 + i % 5, 1), windows_of(CLOSED + i % 3)};
        bs_buf replies[3] = {0};
        bs_jobs_read(r, replies, 3, i % 2, (uint32_t)(i % 6));
        for (int k = 0; k < 3; k++) bs_buf_free(&replies[k]);
      } else if (n == 1) {
        bs_write w = {.kind = i % 5, .pid = 20 + i % 5, .id = (uint32_t)(i % 3)};
        bs_jobs_write(&w, 0);
      } else if (n == 2) {
        bs_post(i % (BS_NOTIFICATION + 1), i % 3, 0, "x");
        if (i % 20 == 0) bs_jobs_forget(20 + i % 5);
        usleep(500);
      } else {
        bs_next(1);
      }
    }
  });
  bs_jobs_restore_all(5000);
  hang_ms = 0;
  step_ms = 0;
  drain();
}

// ---- Files and processes ----

static NSString *scratch;

static NSString *in_scratch(NSString *name) { return [scratch stringByAppendingPathComponent:name]; }
static void write_text(NSString *path, NSString *text) {
  CHECK([text writeToFile:path atomically:NO encoding:NSUTF8StringEncoding error:NULL]);
}
static void watch(NSString *path) { bs_watch_file((const uint8_t *)path.UTF8String, strlen(path.UTF8String)); }

static void test_watch_file(void) {
  drain();
  NSString *file = in_scratch(@"config.toml"), *other = in_scratch(@"new.toml");
  write_text(file, @"a");
  watch(file);
  usleep(50000);
  uint64_t start = bs_now_ns();
  for (int i = 0; i < 5; i++) {
    write_text(file, @"b");
    usleep(50000);
  }
  CHECK(next(2000).kind == BS_FILE_CHANGED);
  CHECK(ms_since(start) >= 380);  // 200 ms after the last write, not the first
  CHECK(next(300).kind == -1);
  for (int i = 0; i < 3; i++) {  // renamed over, more than once
    write_text(other, @"c");
    CHECK(rename(other.UTF8String, file.UTF8String) == 0);
    CHECK(next(2000).kind == BS_FILE_CHANGED);
    CHECK(next(250).kind == -1);
  }
  write_text(file, @"d");  // the new file is watched
  CHECK(next(2000).kind == BS_FILE_CHANGED);
  unlink(file.UTF8String);
  CHECK(next(2000).kind == BS_FILE_CHANGED);
  usleep(300000);
  write_text(file, @"e");
  CHECK(next(2000).kind == BS_FILE_CHANGED);
  CHECK(next(300).kind == -1);
  bs_watch_file(NULL, 0);
  usleep(20000);
  write_text(file, @"f");
  CHECK(next(400).kind == -1);
}

static void put_list(bs_buf *b, NSArray<NSString *> *list) {
  bs_put_u32(b, (uint32_t)list.count);
  for (NSString *s in list) bs_put_str(b, s.UTF8String);
}

static int32_t spawn(NSString *program, NSArray *args, NSArray *env) {
  bs_buf b = {0};
  bs_put_str(&b, program.UTF8String);
  put_list(&b, args);
  put_list(&b, env);
  int32_t pid = bs_spawn(b.data, b.len);
  bs_buf_free(&b);
  return pid;
}

static bool reaped(int32_t pid) {
  for (int i = 0; i < 400; i++) {
    if (kill(pid, 0) != 0) return true;
    usleep(5000);
  }
  return false;
}

static void test_spawn(void) {
  setenv("BS_TEST_LEAK", "1", 1);
  NSString *out = in_scratch(@"out.txt");
  NSString *script = [NSString stringWithFormat:
    @"{ /usr/bin/env | /usr/bin/sort; /bin/ps -o pid=,pgid= -p $$; /usr/bin/wc -c; echo \"$1\"; } > '%@'", out];
  int32_t pid = spawn(@"/bin/bash", @[ @"-c", script, @"me", @"a b\"é" ], @[ @"PATH=/bin", @"X=1 2" ]);
  CHECK(pid > 0 && reaped(pid));
  NSString *text = [NSString stringWithContentsOfFile:out encoding:NSUTF8StringEncoding error:NULL];
  CHECK([text containsString:@"PATH=/bin\n"] && [text containsString:@"X=1 2\n"] && [text containsString:@"a b\"é\n"]);
  CHECK(![text containsString:@"BS_TEST_LEAK"] && ![text containsString:@"HOME="]);
  NSString *ids = [NSString stringWithFormat:@"%d", pid];
  CHECK([text componentsSeparatedByString:ids].count == 3);  // its own group
  CHECK(spawn(@"/no/such/program", @[], @[]) == -ENOENT);
}

static void test_spawned_processes_are_reaped(void) {
  int32_t pids[50];
  for (int i = 0; i < 50; i++) pids[i] = spawn(@"/usr/bin/true", @[], @[]);
  for (int i = 0; i < 50; i++) CHECK(pids[i] > 0 && reaped(pids[i]));
  CHECK(waitpid(-1, NULL, WNOHANG) == -1 && errno == ECHILD);
}

static void test_bad_wire(void) {
  bs_buf b = {0};
  bs_put_str(&b, "/usr/bin/true");
  bs_put_u32(&b, 1);
  bs_put_str(&b, "x");
  bs_put_u32(&b, 0);
  for (size_t len = 0; len < b.len; len++) {
    uint8_t *exact = malloc(len + 1);  // so that the address sanitizer sees a read past the end
    memcpy(exact, b.data, len);
    exact = realloc(exact, len ? len : 1);
    CHECK(bs_spawn(exact, len) == -EINVAL);
    free(exact);
  }
  b.data[17] = 0xff;  // a huge count
  b.data[20] = 0xff;
  CHECK(bs_spawn(b.data, b.len) == -EINVAL);
  bs_buf_free(&b);
  uint8_t request[BS_REQUEST_SIZE] = {BS_READ_KINDS};
  bs_request r;
  CHECK(!bs_decode_request(request, &r));
}

static void test_screens(void) {
  bs_screens_publish();
  bs_screens_publish();
  int64_t len = bs_screens();
  CHECK(len >= 4);
  uint8_t *wire = malloc((size_t)len);
  bs_take(wire, (size_t)len);
  bs_reader r = {wire, (size_t)len, true};
  uint32_t count = bs_get_u32(&r);
  int mains = 0;
  for (uint32_t i = 0; i < count; i++) {
    free(bs_get_str(&r));
    double v[8];
    for (int k = 0; k < 64; k++) ((uint8_t *)v)[k] = bs_get_u8(&r);
    CHECK(v[2] > 0 && v[3] > 0 && v[4] >= v[0] && v[5] >= v[1] && v[6] <= v[2] && v[7] <= v[3]);
    if (bs_get_u8(&r)) {
      mains++;
      CHECK(v[0] == 0 && v[1] == 0);
    }
  }
  CHECK(r.ok && r.left == 0);
  CHECK(count == 0 || mains == 1);
  printf("  %u screens\n", count);
  free(wire);
}

// ---- The bytes mac/codec_tests.blood decodes ----

static NSString *hex(bs_buf *b) {
  NSMutableString *s = [NSMutableString new];
  for (size_t i = 0; i < b->len; i++) [s appendFormat:@"%02x", b->data[i]];
  bs_buf_free(b);
  return s;
}

static NSString *golden(void) {
  bs_buf replies = {0}, event = {0}, screen = {0}, apps = {0};
  bs_put_u8(&replies, BS_REPLY_TIMEOUT);
  bs_put_u8(&replies, BS_REPLY_ABSENT);
  bs_found_window windows[] = {
    {.id = 7, .listed = true, .close = true, .minimize = true, .subrole = "AXStandardWindow"},
    {.id = 4000000000, .fullscreen = true, .subrole = ""},
  };
  bs_reply_windows(&replies, windows, 2);
  bs_reply_u32(&replies, BS_REPLY_FOCUSED, 7);
  bs_reply_u64(&replies, BS_REPLY_COUNT, 3);
  bs_reply_frame(&replies, (bs_rect){-10.5, 20, 300, 400.25});
  bs_reply_str(&replies, BS_REPLY_TITLE, "héllo");
  bs_reply_state(&replies, 2);
  bs_snapshot s = {
    .subrole = {BS_PRESENT, "AXDialog"}, .title = {BS_ABSENT, NULL}, .identifier = {BS_TIMEOUT, NULL},
    .close = {BS_PRESENT, {BS_PRESENT, true}}, .fullscreen = {BS_PRESENT, {BS_TIMEOUT, false}},
    .zoom = {BS_ABSENT, {BS_PRESENT, false}}, .minimize = {BS_TIMEOUT, {BS_PRESENT, false}},
    .is_focused = {BS_PRESENT, false}, .is_main = {BS_ABSENT, false}, .is_focused_window_of_app = {BS_PRESENT, true},
  };
  bs_reply_snapshot(&replies, &s);
  bs_reply_u64(&replies, BS_REPLY_LEVEL, (uint64_t)-3);
  bs_reply_str(&replies, BS_REPLY_DUMP, "{\"a\":1}");
  bs_put_event(&event, BS_WINDOW_MOVED, 42, 4000000000, NULL, 0);
  bs_screen screens[] = {
    {.name = "Main", .rect = {0, 0, 1920, 1080}, .visible = {0, 25, 1920, 1055}, .is_main = true},
    {.name = "", .rect = {-100, -200, 100, 200}, .visible = {-100, -200, 100, 200}},
  };
  bs_put_screens(&screen, screens, 2);
  bs_put_u32(&apps, 2);
  bs_put_app(&apps, &(bs_running_app){.pid = 5, .policy = 1, .hidden = true, .bundle_id = "a.b", .name = "A",
                                      .exec_path = "/a", .bundle_path = "/A.app"});
  bs_put_app(&apps, &(bs_running_app){.pid = 6});
  return [NSString stringWithFormat:@"replies %@\nevent %@\nscreens %@\napps %@\n", hex(&replies), hex(&event),
                                    hex(&screen), hex(&apps)];
}

static void test_golden(const char *path) {
  NSString *want = [NSString stringWithContentsOfFile:@(path) encoding:NSUTF8StringEncoding error:NULL];
  NSString *got = golden();
  CHECK([got isEqual:want]);
  if (![got isEqual:want]) fprintf(stderr, "%s", got.UTF8String);
}

#define RUN(f, ...)                                                   \
  do {                                                                \
    int before = failures;                                            \
    @autoreleasepool {                                                \
      f(__VA_ARGS__);                                                 \
    }                                                                 \
    printf("%s %s\n", failures == before ? "ok  " : "FAIL", #f);      \
  } while (0)

// Arguments: golden.txt and an empty directory.
int main(int argc, char **argv) {
  if (argc != 3) return 2;
  setvbuf(stdout, NULL, _IOLBF, 0);
  scratch = @(argv[2]);
  bs_jobs_start(&fake);
  RUN(test_golden, argv[1]);
  RUN(test_queue_order);
  RUN(test_queue_coalescing);
  RUN(test_queue_wait);
  RUN(test_hotkeys_follow_their_key);
  RUN(test_read_keeps_order);
  RUN(test_apps_run_at_the_same_time);
  RUN(test_timeout_only_for_the_hung_app);
  RUN(test_urgent_event_cancels);
  RUN(test_cancel_stops_a_running_job);
  RUN(test_late_windows_ask_for_another_look);
  RUN(test_windows_of_an_app_that_opens_slowly);
  RUN(test_windows_behind_a_slow_write);
  RUN(test_app_that_is_always_too_slow);
  RUN(test_app_that_cannot_be_opened);
  RUN(test_gone_app_is_dropped);
  RUN(test_one_write_slot_per_window);
  RUN(test_reads_see_earlier_writes);
  RUN(test_close_cancels_the_slot);
  RUN(test_one_focus_slot_for_all_apps);
  RUN(test_waiting_write);
  RUN(test_restore_all);
  RUN(test_storm);
  RUN(test_watch_file);
  RUN(test_spawn);
  RUN(test_spawned_processes_are_reaped);
  RUN(test_bad_wire);
  RUN(test_screens);
  printf("%d failures\n", failures);
  return failures != 0;
}
