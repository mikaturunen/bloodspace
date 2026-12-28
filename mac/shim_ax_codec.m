// The bytes that go to and come from Blood. Everything is little-endian, as arm64 is.
#include "shim_ax.h"
#include <stdlib.h>
#include <string.h>

static void *or_die(void *p) {
  if (!p) abort();
  return p;
}

void bs_buf_free(bs_buf *b) {
  free(b->data);
  *b = (bs_buf){0};
}

void bs_put_bytes(bs_buf *b, const void *data, size_t len) {
  if (len == 0) return;
  if (b->cap - b->len < len) {
    b->cap = (b->len + len) * 2;
    b->data = or_die(realloc(b->data, b->cap));
  }
  memcpy(b->data + b->len, data, len);
  b->len += len;
}

void bs_put_u8(bs_buf *b, uint8_t v) { bs_put_bytes(b, &v, sizeof v); }
void bs_put_u32(bs_buf *b, uint32_t v) { bs_put_bytes(b, &v, sizeof v); }
void bs_put_u64(bs_buf *b, uint64_t v) { bs_put_bytes(b, &v, sizeof v); }
void bs_put_f64(bs_buf *b, double v) { bs_put_bytes(b, &v, sizeof v); }

static void put_text(bs_buf *b, const char *text, size_t len) {
  bs_put_u32(b, (uint32_t)len);
  bs_put_bytes(b, text, len);
}
void bs_put_str(bs_buf *b, const char *utf8) { put_text(b, utf8, utf8 ? strlen(utf8) : 0); }

static const uint8_t *get(bs_reader *r, size_t len) {
  if (!r->ok || r->left < len) {
    r->ok = false;
    return NULL;
  }
  const uint8_t *at = r->data;
  r->data += len;
  r->left -= len;
  return at;
}

uint8_t bs_get_u8(bs_reader *r) {
  const uint8_t *at = get(r, 1);
  return at ? *at : 0;
}

uint32_t bs_get_u32(bs_reader *r) {
  const uint8_t *at = get(r, 4);
  uint32_t v = 0;
  if (at) memcpy(&v, at, sizeof v);
  return v;
}

char *bs_get_str(bs_reader *r) {
  uint32_t len = bs_get_u32(r);
  const uint8_t *at = get(r, len);
  if (!at) return NULL;
  if (len > 0 && memchr(at, 0, len)) {
    r->ok = false;
    return NULL;
  }
  char *s = or_die(malloc((size_t)len + 1));
  memcpy(s, at, len);
  s[len] = 0;
  return s;
}

static _Thread_local bs_buf given;

int64_t bs_give(bs_buf *b) {
  bs_buf_free(&given);
  given = *b;
  *b = (bs_buf){0};
  return (int64_t)given.len;
}

void bs_take(uint8_t *out, size_t cap) {
  size_t len = given.len < cap ? given.len : cap;
  if (len > 0) memcpy(out, given.data, len);
  bs_buf_free(&given);
}

bool bs_decode_request(const uint8_t *wire, bs_request *out) {
  *out = (bs_request){.kind = wire[0], .keep_missing = wire[1] != 0};
  memcpy(&out->pid, wire + 4, 4);
  memcpy(&out->id, wire + 8, 4);
  return out->kind < BS_READ_KINDS;
}

void bs_reply_windows(bs_buf *b, const bs_found_window *windows, uint32_t count) {
  bs_put_u8(b, BS_REPLY_WINDOWS);
  bs_put_u32(b, count);
  for (uint32_t i = 0; i < count; i++) {
    const bs_found_window *w = &windows[i];
    bs_put_u32(b, w->id);
    bs_put_u8(b, w->listed);
    bs_put_str(b, w->subrole);
    bs_put_u8(b, w->close);
    bs_put_u8(b, w->fullscreen);
    bs_put_u8(b, w->minimize);
  }
}

void bs_reply_u32(bs_buf *b, uint8_t kind, uint32_t v) {
  bs_put_u8(b, kind);
  bs_put_u32(b, v);
}

void bs_reply_u64(bs_buf *b, uint8_t kind, uint64_t v) {
  bs_put_u8(b, kind);
  bs_put_u64(b, v);
}

static void put_rect(bs_buf *b, bs_rect r) {
  bs_put_f64(b, r.x);
  bs_put_f64(b, r.y);
  bs_put_f64(b, r.width);
  bs_put_f64(b, r.height);
}

void bs_reply_frame(bs_buf *b, bs_rect frame) {
  bs_put_u8(b, BS_REPLY_FRAME);
  put_rect(b, frame);
}

void bs_reply_str(bs_buf *b, uint8_t kind, const char *utf8) {
  bs_put_u8(b, kind);
  bs_put_str(b, utf8);
}

void bs_reply_state(bs_buf *b, uint8_t state) {
  bs_put_u8(b, BS_REPLY_STATE);
  bs_put_u8(b, state);
}

static void put_attr_str(bs_buf *b, bs_attr_str a) {
  bs_put_u8(b, (uint8_t)a.is);
  if (a.is == BS_PRESENT) bs_put_str(b, a.value);
}

static void put_attr_bool(bs_buf *b, bs_attr_bool a) {
  bs_put_u8(b, (uint8_t)a.is);
  if (a.is == BS_PRESENT) bs_put_u8(b, a.value);
}

static void put_attr_button(bs_buf *b, bs_attr_button a) {
  bs_put_u8(b, (uint8_t)a.is);
  if (a.is == BS_PRESENT) put_attr_bool(b, a.enabled);
}

void bs_reply_snapshot(bs_buf *b, const bs_snapshot *s) {
  bs_put_u8(b, BS_REPLY_SNAPSHOT);
  put_attr_str(b, s->subrole);
  put_attr_str(b, s->title);
  put_attr_str(b, s->identifier);
  put_attr_button(b, s->close);
  put_attr_button(b, s->fullscreen);
  put_attr_button(b, s->zoom);
  put_attr_button(b, s->minimize);
  put_attr_bool(b, s->is_focused);
  put_attr_bool(b, s->is_main);
  put_attr_bool(b, s->is_focused_window_of_app);
}

void bs_put_event(bs_buf *b, int32_t kind, int64_t x, int64_t y, const char *text, size_t len) {
  bs_put_u32(b, (uint32_t)kind);
  bs_put_u64(b, (uint64_t)x);
  bs_put_u64(b, (uint64_t)y);
  put_text(b, text, len);
}

void bs_put_screens(bs_buf *b, const bs_screen *screens, uint32_t count) {
  bs_put_u32(b, count);
  for (uint32_t i = 0; i < count; i++) {
    bs_put_str(b, screens[i].name);
    put_rect(b, screens[i].rect);
    put_rect(b, screens[i].visible);
    bs_put_u8(b, screens[i].is_main);
  }
}

void bs_put_optional_str(bs_buf *b, const char *utf8) {
  bs_put_u8(b, utf8 != NULL);
  if (utf8) bs_put_str(b, utf8);
}

void bs_put_app(bs_buf *b, const bs_running_app *app) {
  bs_put_u32(b, (uint32_t)app->pid);
  bs_put_u8(b, app->policy);
  bs_put_u8(b, app->hidden);
  bs_put_optional_str(b, app->bundle_id);
  bs_put_optional_str(b, app->name);
  bs_put_optional_str(b, app->exec_path);
  bs_put_optional_str(b, app->bundle_path);
}
