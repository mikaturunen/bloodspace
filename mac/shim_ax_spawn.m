// Child processes for `exec-and-forget` and callbacks: in their own session, reaped when they end.
#include "shim_ax.h"
#include <dispatch/dispatch.h>
#include <errno.h>
#include <fcntl.h>
#include <signal.h>
#include <spawn.h>
#include <stdlib.h>
#include <sys/wait.h>
#include <unistd.h>

static void reap(pid_t pid) {
  dispatch_queue_t queue = dispatch_get_global_queue(QOS_CLASS_UTILITY, 0);
  dispatch_source_t ended = dispatch_source_create(DISPATCH_SOURCE_TYPE_PROC, (uintptr_t)pid, DISPATCH_PROC_EXIT, queue);
  dispatch_source_set_event_handler(ended, ^{
    while (waitpid(pid, NULL, 0) < 0 && errno == EINTR) {}
    dispatch_source_cancel(ended);
  });
  dispatch_activate(ended);
}

static void free_list(char **list) {
  for (size_t i = 0; list[i]; i++) free(list[i]);
  free(list);
}

// Puts `first` in front. A failed reader leaves a shorter list.
static char **get_list(bs_reader *r, char *first) {
  uint32_t count = bs_get_u32(r);
  if (count > r->left / 4) r->ok = false;  // each string takes at least its length
  if (!r->ok) count = 0;
  size_t start = first != NULL;
  char **list = calloc(count + start + 1, sizeof *list);
  if (!list) abort();
  if (first) list[0] = first;
  for (size_t i = 0; r->ok && i < count; i++) list[start + i] = bs_get_str(r);
  return list;
}

static void set_files(posix_spawn_file_actions_t *files) {
  posix_spawn_file_actions_init(files);
  posix_spawn_file_actions_addopen(files, 0, "/dev/null", O_RDONLY, 0);
  for (int fd = 1; fd <= 2; fd++) {
    if (fcntl(fd, F_GETFD) >= 0) posix_spawn_file_actions_addinherit_np(files, fd);
    else posix_spawn_file_actions_addopen(files, fd, "/dev/null", O_WRONLY, 0);
  }
}

static void set_attributes(posix_spawnattr_t *attr) {
  sigset_t none, all;
  sigemptyset(&none);
  sigfillset(&all);
  posix_spawnattr_init(attr);
  posix_spawnattr_setsigmask(attr, &none);
  posix_spawnattr_setsigdefault(attr, &all);
  posix_spawnattr_setflags(attr, POSIX_SPAWN_SETSID | POSIX_SPAWN_CLOEXEC_DEFAULT |
                                   POSIX_SPAWN_SETSIGMASK | POSIX_SPAWN_SETSIGDEF);
}

int32_t bs_spawn(const uint8_t *wire, size_t len) {
  bs_reader r = {wire, len, true};
  char *program = bs_get_str(&r);
  char **args = get_list(&r, program);
  char **env = get_list(&r, NULL);
  pid_t pid = 0;
  int e = EINVAL;
  if (r.ok && r.left == 0) {
    posix_spawn_file_actions_t files;
    posix_spawnattr_t attr;
    set_files(&files);
    set_attributes(&attr);
    e = posix_spawn(&pid, program, &files, &attr, args, env);
    posix_spawn_file_actions_destroy(&files);
    posix_spawnattr_destroy(&attr);
  }
  free_list(args);
  free_list(env);
  if (e != 0) return -e;
  reap(pid);
  return pid;
}
