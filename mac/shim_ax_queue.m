// The event queue: the only way from macOS to the Blood core.
#include "shim_ax.h"
#include <dispatch/dispatch.h>
#include <pthread.h>
#include <stdlib.h>
#include <string.h>
#include <sys/queue.h>
#include <time.h>

static pthread_mutex_t mutex = PTHREAD_MUTEX_INITIALIZER;
static pthread_cond_t changed = PTHREAD_COND_INITIALIZER;

void bs_lock(void) { pthread_mutex_lock(&mutex); }
void bs_unlock(void) { pthread_mutex_unlock(&mutex); }
void bs_wake(void) { pthread_cond_broadcast(&changed); }
uint64_t bs_now_ns(void) { return clock_gettime_nsec_np(CLOCK_UPTIME_RAW); }

bool bs_wait_until(uint64_t deadline_ns) {
  if (deadline_ns == BS_FOREVER) {
    pthread_cond_wait(&changed, &mutex);
    return true;
  }
  uint64_t now = bs_now_ns();
  if (now >= deadline_ns) return false;
  uint64_t left = deadline_ns - now;
  struct timespec wait = {.tv_sec = (time_t)(left / NSEC_PER_SEC), .tv_nsec = (long)(left % NSEC_PER_SEC)};
  pthread_cond_timedwait_relative_np(&changed, &mutex, &wait);
  return true;
}

typedef struct event {
  TAILQ_ENTRY(event) link;
  int64_t a, b;
  size_t len;
  char text[];
} event;
TAILQ_HEAD(event_list, event);

enum { KINDS = BS_NOTIFICATION + 1 };
static struct event_list queued[KINDS];

static struct event_list *list_of(int kind) {
  if (!queued[kind].tqh_last) TAILQ_INIT(&queued[kind]);
  return &queued[kind];
}

static void drop(int kind, event *e) {
  TAILQ_REMOVE(list_of(kind), e, link);
  free(e);
}

static bool each_one_counts(int kind) {
  return kind == BS_REQUEST || kind == BS_KEY_PRESSED || kind == BS_MENU;
}

static void post_locked(int kind, int64_t a, int64_t b, const void *text, size_t len) {
  if (!each_one_counts(kind)) {
    event *e, *next;
    TAILQ_FOREACH_SAFE(e, list_of(kind), link, next) {
      if (e->a == a && e->b == b && e->len == len && (len == 0 || !memcmp(e->text, text, len)))
        drop(kind, e);
    }
  }
  event *e = calloc(1, sizeof *e + len);
  if (!e) abort();
  e->a = a;
  e->b = b;
  e->len = len;
  if (len > 0) memcpy(e->text, text, len);
  TAILQ_INSERT_TAIL(list_of(kind), e, link);
  bs_wake();
}

void bs_post_bytes(int32_t kind, int64_t a, int64_t b, const uint8_t *text, size_t len) {
  if (kind < 0 || kind >= KINDS) return;
  bs_lock();
  post_locked(kind, a, b, text, len);
  bs_unlock();
}

void bs_post(int32_t kind, int64_t a, int64_t b, const char *text) {
  bs_post_bytes(kind, a, b, (const uint8_t *)text, text ? strlen(text) : 0);
}

bool bs_urgent_waits(void) {
  for (int kind = BS_QUIT; kind <= BS_MENU; kind++) {
    if (!TAILQ_EMPTY(list_of(kind))) return true;
  }
  return false;
}

static bool take_first(bs_buf *out) {
  for (int kind = 0; kind < KINDS; kind++) {
    event *e = TAILQ_FIRST(list_of(kind));
    if (!e) continue;
    bs_put_event(out, kind, e->a, e->b, e->text, e->len);
    drop(kind, e);
    return true;
  }
  return false;
}

int64_t bs_next(int64_t timeout_ms) {
  uint64_t deadline = timeout_ms < 0 ? BS_FOREVER : bs_now_ns() + (uint64_t)timeout_ms * NSEC_PER_MSEC;
  bs_buf out = {0};
  bs_lock();
  bool found = take_first(&out);
  while (!found && bs_wait_until(deadline)) found = take_first(&out);
  bs_unlock();
  return found ? bs_give(&out) : -1;
}

static bs_key *keys;
static size_t key_count;

static int64_t index_of(const bs_key *in, size_t count, bs_key key) {
  for (size_t i = 0; i < count; i++) {
    if (in[i].code == key.code && in[i].mods == key.mods) return (int64_t)i;
  }
  return -1;
}

static bs_key *copy_keys(const bs_key *from, size_t count) {
  bs_key *to = calloc(count + 1, sizeof *to);
  if (!to) abort();
  if (count > 0) memcpy(to, from, count * sizeof *to);
  return to;
}

void bs_keys_replace(const bs_key *new_keys, size_t count) {
  bs_key *copy = copy_keys(new_keys, count);
  bs_lock();
  event *e, *next;
  TAILQ_FOREACH_SAFE(e, list_of(BS_KEY_PRESSED), link, next) {
    bool known = e->a >= 0 && (size_t)e->a < key_count;
    int64_t index = known ? index_of(copy, count, keys[e->a]) : -1;
    if (index < 0) drop(BS_KEY_PRESSED, e);
    else e->a = index;
  }
  free(keys);
  keys = copy;
  key_count = count;
  bs_unlock();
}

size_t bs_keys_copy(bs_key **out) {
  bs_lock();
  size_t count = key_count;
  *out = copy_keys(keys, count);
  bs_unlock();
  return count;
}

void bs_key_pressed(bs_key key) {
  bs_lock();
  int64_t index = index_of(keys, key_count, key);
  if (index >= 0) post_locked(BS_KEY_PRESSED, index, 0, NULL, 0);
  bs_unlock();
}
