// One thread with a run loop per app, and the jobs that wait for it. A hung app only blocks its own
// thread. The accessibility calls themselves are behind `bs_backend`.
#include "shim_ax.h"
#import <Foundation/Foundation.h>
#include <pthread.h>
#include <stdlib.h>
#include <string.h>
#include <sys/queue.h>

BS_LINK(Foundation);

struct bs_job {
  TAILQ_ENTRY(bs_job) link;
  int refs;
  bool queued, done, is_write;
  atomic_bool cancelled;
  // Where the answer goes. NULL once the read is over, so a late answer goes nowhere.
  struct batch *batch;
  size_t index;
  bs_request read;
  bs_write write;
};
TAILQ_HEAD(job_list, bs_job);

typedef struct batch {
  bs_buf *replies;
  size_t left;
} batch;

typedef struct app {
  LIST_ENTRY(app) link;
  int32_t pid;
  bool stopping;
  // The last wait for this app ran out and it has finished nothing since.
  bool stuck;
  CFRunLoopRef loop;  // NULL until `open` succeeds
  CFRunLoopSourceRef source;
  void *state;
  struct job_list waiting;
  // Frame, fullscreen and minimise jobs that aren't done, at most one per window.
  bs_job **slots;
  size_t slot_count;
  bs_buf last_windows;
  // `last_windows` came after the deadline of its read, so nobody has it yet.
  bool late;
  bool late_keeps_missing;
} app;

static LIST_HEAD(, app) apps;
static const bs_backend *backend;
static bs_job *focus_slot;

void bs_jobs_start(const bs_backend *b) {
  bs_lock();
  backend = b;
  bs_unlock();
}

bool bs_job_cancelled(const bs_job *job) { return atomic_load(&job->cancelled); }

// ---- Everything below runs with the lock held, unless it says otherwise. ----

static bs_job *new_job(void) {
  bs_job *job = calloc(1, sizeof *job);
  if (!job) abort();
  job->refs = 1;
  return job;
}

static void release(bs_job *job) {
  if (--job->refs == 0) free(job);
}

static app *find_app(int32_t pid) {
  app *a;
  LIST_FOREACH(a, &apps, link) {
    if (a->pid == pid) return a;
  }
  return NULL;
}

static void clear_slot(app *a, bs_job *job) {
  for (size_t i = 0; i < a->slot_count; i++) {
    if (a->slots[i] != job) continue;
    a->slots[i] = a->slots[--a->slot_count];
    release(job);
    return;
  }
}

static void answer(bs_job *job, bs_buf *reply) {
  if (!job->batch) return;
  bs_buf *to = &job->batch->replies[job->index];
  bs_buf_free(to);
  *to = *reply;
  *reply = (bs_buf){0};
  job->batch->left--;
  job->batch = NULL;
}

static bool reads_windows(const bs_job *job) { return !job->is_write && job->read.kind == BS_READ_WINDOWS; }

// A timeout made the core keep its old windows. If the late answer is news, the core must look again.
static void note_windows(app *a, const bs_job *job, const bs_buf *reply) {
  if (!reads_windows(job) || bs_job_cancelled(job)) return;
  if (reply->len == 0 || reply->data[0] != BS_REPLY_WINDOWS) return;
  if (job->batch) a->late = false;
  bool same = reply->len == a->last_windows.len && !memcmp(reply->data, a->last_windows.data, reply->len);
  if (same) return;
  a->last_windows.len = 0;
  bs_put_bytes(&a->last_windows, reply->data, reply->len);
  if (job->batch) return;
  a->late = true;
  a->late_keeps_missing = job->read.keep_missing;
  bs_unlock();
  bs_post(BS_NOTIFICATION, 0, 0, "BloodspaceLateWindows");
  bs_lock();
}

static void finish(app *a, bs_job *job, bs_buf *reply) {
  if (reply->len == 0) bs_put_u8(reply, BS_REPLY_ABSENT);
  answer(job, reply);
  bs_buf_free(reply);
  job->done = true;
  clear_slot(a, job);
  if (focus_slot == job) {
    focus_slot = NULL;
    release(job);
  }
  release(job);
  bs_wake();
}

static void unqueue(app *a, bs_job *job) {
  TAILQ_REMOVE(&a->waiting, job, link);
  job->queued = false;
}

static void finish_waiting(app *a) {
  bs_job *job;
  while ((job = TAILQ_FIRST(&a->waiting))) {
    unqueue(a, job);
    finish(a, job, &(bs_buf){0});
  }
}

static void signal_app(app *a) {
  if (!a->loop) return;
  CFRunLoopSourceSignal(a->source);
  CFRunLoopWakeUp(a->loop);
}

static void enqueue(app *a, bs_job *job) {
  TAILQ_INSERT_TAIL(&a->waiting, job, link);
  job->queued = true;
  signal_app(a);
}

// Without the lock, on the app's thread.
static void run_job(app *a, bs_job *job, bs_buf *reply) {
  if (bs_job_cancelled(job)) return;
  @autoreleasepool {
    if (job->is_write) backend->write(a->state, &job->write, job);
    else backend->read(a->state, &job->read, job, reply);
  }
}

// One job per call, so that the run loop can deliver notifications between two jobs.
static void step(void *info) {
  app *a = info;
  bs_lock();
  bs_job *job = TAILQ_FIRST(&a->waiting);
  if (a->stopping || !job) {
    if (a->stopping) CFRunLoopStop(a->loop);
    bs_unlock();
    return;
  }
  unqueue(a, job);
  bs_unlock();

  bs_buf reply = {0};
  run_job(a, job, &reply);

  bs_lock();
  note_windows(a, job, &reply);
  finish(a, job, &reply);
  a->stuck = false;
  if (a->stopping || !TAILQ_EMPTY(&a->waiting)) CFRunLoopSourceSignal(a->source);
  bs_unlock();
}

static void unlink_app(app *a) {
  if (a->stopping) return;
  a->stopping = true;
  LIST_REMOVE(a, link);
}

static void *app_main(void *arg) {
  app *a = arg;
  pthread_setname_np([NSString stringWithFormat:@"app %d", a->pid].UTF8String);
  @autoreleasepool {
    a->state = backend->open(a->pid);
  }
  bs_lock();
  bool run = a->state && !a->stopping;
  if (run) {
    CFRunLoopSourceContext context = {.info = a, .perform = step};
    a->source = CFRunLoopSourceCreate(NULL, 0, &context);
    a->loop = CFRunLoopGetCurrent();
    CFRunLoopAddSource(a->loop, a->source, kCFRunLoopDefaultMode);
    if (!TAILQ_EMPTY(&a->waiting)) signal_app(a);
  }
  bs_unlock();
  if (run) CFRunLoopRun();

  bs_lock();
  unlink_app(a);
  finish_waiting(a);
  a->loop = NULL;
  bs_unlock();
  if (a->state) {
    @autoreleasepool {
      backend->close(a->state);
    }
  }
  if (a->source) {
    CFRunLoopSourceInvalidate(a->source);
    CFRelease(a->source);
  }
  bs_buf_free(&a->last_windows);
  free(a->slots);
  free(a);
  return NULL;
}

static app *start_app(int32_t pid) {
  app *a = calloc(1, sizeof *a);
  if (!a) abort();
  a->pid = pid;
  TAILQ_INIT(&a->waiting);
  pthread_attr_t attr;
  pthread_attr_init(&attr);
  pthread_attr_setdetachstate(&attr, PTHREAD_CREATE_DETACHED);
  pthread_attr_set_qos_class_np(&attr, QOS_CLASS_USER_INITIATED, 0);
  pthread_t thread;
  bool started = pthread_create(&thread, &attr, app_main, a) == 0;
  pthread_attr_destroy(&attr);
  if (!started) {
    free(a);
    return NULL;
  }
  LIST_INSERT_HEAD(&apps, a, link);
  return a;
}

static void stop_app(app *a) {
  unlink_app(a);
  finish_waiting(a);
  signal_app(a);
}

static void stop_gone_apps(void) {
  app *a, *next;
  LIST_FOREACH_SAFE(a, &apps, link, next) {
    if (backend->gone(a->pid)) stop_app(a);
  }
}

static void cancel(app *a, bs_job *job) {
  atomic_store(&job->cancelled, true);
  if (!job->queued) return;
  unqueue(a, job);
  finish(a, job, &(bs_buf){0});
}

static void cancel_slot(app *a, uint32_t window) {
  for (size_t i = 0; i < a->slot_count; i++) {
    if (a->slots[i]->write.id != window) continue;
    bs_job *job = a->slots[i];
    job->refs++;
    clear_slot(a, job);
    cancel(a, job);
    release(job);
    return;
  }
}

static void fill_slot(app *a, bs_job *job) {
  bs_job **grown = realloc(a->slots, (a->slot_count + 1) * sizeof *grown);
  if (!grown) abort();
  a->slots = grown;
  a->slots[a->slot_count++] = job;
  job->refs++;
}

static void cancel_focus(void) {
  bs_job *job = focus_slot;
  if (!job) return;
  focus_slot = NULL;
  app *a = find_app(job->write.pid);
  atomic_store(&job->cancelled, true);
  if (a && job->queued) cancel(a, job);
  release(job);
}

// An app that is always too slow would never get its windows managed. So the answer that came too
// late for one read counts for the next one, unless the app is faster this time.
static void answer_with_late_windows(app *a, bs_job *job) {
  if (!a->late || a->late_keeps_missing != job->read.keep_missing) return;
  a->late = false;
  bs_buf reply = {0};
  bs_put_bytes(&reply, a->last_windows.data, a->last_windows.len);
  answer(job, &reply);
}

// Detaches what isn't answered. A cancelled read also stops the job that runs now. After a timeout
// it goes on, and a read of windows also stays in the queue, because its answer still matters.
static void end_batch(batch *b, bs_job **jobs, size_t count, bool cancelled) {
  for (size_t i = 0; i < count; i++) {
    bs_job *job = jobs[i];
    if (!job) continue;
    if (job->batch == b) {
      app *a = find_app(job->read.pid);
      bool keep = !cancelled && a && reads_windows(job);
      if (keep) answer_with_late_windows(a, job);
      job->batch = NULL;
      if (keep) {
        release(job);
        continue;
      }
      if (a && job->queued) cancel(a, job);
      else if (cancelled) atomic_store(&job->cancelled, true);
    }
    release(job);
  }
}

// The new read asks the same, so the old one would only make the app slower.
static void drop_abandoned_windows_reads(app *a) {
  bs_job *job, *next;
  TAILQ_FOREACH_SAFE(job, &a->waiting, link, next) {
    if (reads_windows(job) && !job->batch) cancel(a, job);
  }
}

static bs_job *submit_read(const bs_request *r, batch *b, size_t index) {
  app *a = find_app(r->pid);
  if (!a) a = start_app(r->pid);
  if (!a) {
    bs_put_u8(&b->replies[index], BS_REPLY_ABSENT);
    return NULL;
  }
  if (r->kind == BS_READ_WINDOWS) drop_abandoned_windows_reads(a);
  bs_job *job = new_job();
  job->read = *r;
  job->batch = b;
  job->index = index;
  job->refs++;
  b->left++;
  enqueue(a, job);
  return job;
}

// ---- Called from outside, without the lock. ----

bool bs_jobs_read(const bs_request *requests, bs_buf *replies, size_t count, bool cancellable,
                  uint32_t timeout_ms) {
  uint64_t deadline = bs_now_ns() + timeout_ms * NSEC_PER_MSEC;
  bs_job **jobs = calloc(count + 1, sizeof *jobs);
  if (!jobs) abort();
  batch b = {.replies = replies};
  bs_lock();
  bool cancelled = cancellable && bs_urgent_waits();
  if (!cancelled && backend) {
    stop_gone_apps();
    for (size_t i = 0; i < count; i++) {
      if (replies[i].len == 0) jobs[i] = submit_read(&requests[i], &b, i);
    }
  }
  while (!cancelled && b.left > 0 && bs_wait_until(deadline)) cancelled = cancellable && bs_urgent_waits();
  end_batch(&b, jobs, count, cancelled);
  bs_unlock();
  free(jobs);
  for (size_t i = 0; i < count; i++) {
    if (replies[i].len == 0) bs_put_u8(&replies[i], backend ? BS_REPLY_TIMEOUT : BS_REPLY_ABSENT);
  }
  return !cancelled;
}

static bool wait_for(bs_job *job, uint64_t deadline) {
  while (!job->done) {
    if (!bs_wait_until(deadline)) return false;
  }
  return true;
}

void bs_jobs_write(const bs_write *w, uint32_t wait_ms) {
  uint64_t deadline = bs_now_ns() + wait_ms * NSEC_PER_MSEC;
  bs_lock();
  if (w->kind == BS_WRITE_FOCUS) cancel_focus();
  app *a = find_app(w->pid);
  if (!a) {
    bs_unlock();
    return;
  }
  if (w->kind <= BS_WRITE_CLOSE) cancel_slot(a, w->id);
  bs_job *job = new_job();
  job->is_write = true;
  job->write = *w;
  job->refs++;
  if (w->kind < BS_WRITE_CLOSE) fill_slot(a, job);
  if (w->kind == BS_WRITE_FOCUS) {
    focus_slot = job;
    job->refs++;
  }
  enqueue(a, job);
  if (wait_ms > 0 && !a->stuck && !wait_for(job, deadline)) {
    a = find_app(w->pid);
    if (a) a->stuck = true;
  }
  release(job);
  bs_unlock();
}

void bs_jobs_cancel_focus(void) {
  bs_lock();
  cancel_focus();
  bs_unlock();
}

static void cancel_all(app *a) {
  while (a->slot_count > 0) cancel_slot(a, a->slots[0]->write.id);
  finish_waiting(a);
}

void bs_jobs_restore_all(uint32_t timeout_ms) {
  uint64_t deadline = bs_now_ns() + timeout_ms * NSEC_PER_MSEC;
  bs_lock();
  cancel_focus();
  size_t count = 0;
  app *a;
  LIST_FOREACH(a, &apps, link) count++;
  bs_job **jobs = calloc(count + 1, sizeof *jobs);
  if (!jobs) abort();
  size_t n = 0;
  LIST_FOREACH(a, &apps, link) {
    cancel_all(a);
    bs_job *job = new_job();
    job->is_write = true;
    job->write = (bs_write){.kind = BS_WRITE_RESTORE, .pid = a->pid};
    job->refs++;
    enqueue(a, job);
    jobs[n++] = job;
  }
  for (size_t i = 0; i < n; i++) {
    wait_for(jobs[i], deadline);
    release(jobs[i]);
  }
  bs_unlock();
  free(jobs);
}

void bs_jobs_forget(int32_t pid) {
  bs_lock();
  app *a = find_app(pid);
  if (a) stop_app(a);
  bs_unlock();
}

size_t bs_jobs_app_count(void) {
  bs_lock();
  size_t count = 0;
  app *a;
  LIST_FOREACH(a, &apps, link) count++;
  bs_unlock();
  return count;
}
