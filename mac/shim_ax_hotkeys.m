// Global hotkeys through Carbon, the only API that takes a key away from the focused app without
// the Input Monitoring permission.
#include "shim_ax.h"
#import <Carbon/Carbon.h>
#import <Foundation/Foundation.h>

BS_LINK(Carbon);

static const OSType signature = 'bldS';

// Only used on the main thread.
typedef struct { bs_key key; EventHotKeyRef ref; UInt32 id; } registration;
static registration *registered;
static size_t registered_count;

static UInt32 carbon_modifiers(uint8_t mods) {
  return (mods & 1 ? cmdKey : 0) | (mods & 2 ? optionKey : 0) | (mods & 4 ? controlKey : 0) | (mods & 8 ? shiftKey : 0);
}

static OSStatus on_hotkey(EventHandlerCallRef next, EventRef event, void *info) {
  (void)next;
  (void)info;
  EventHotKeyID pressed;
  OSStatus e = GetEventParameter(event, kEventParamDirectObject, typeEventHotKeyID, NULL, sizeof pressed, NULL, &pressed);
  if (e != noErr || pressed.signature != signature) return eventNotHandledErr;
  for (size_t i = 0; i < registered_count; i++) {
    if (registered[i].id == pressed.id) bs_key_pressed(registered[i].key);
  }
  return noErr;
}

static bool has_key(const bs_key *keys, size_t count, bs_key key) {
  for (size_t i = 0; i < count; i++) {
    if (keys[i].code == key.code && keys[i].mods == key.mods) return true;
  }
  return false;
}

static bool is_registered(bs_key key) {
  for (size_t i = 0; i < registered_count; i++) {
    if (has_key(&registered[i].key, 1, key)) return true;
  }
  return false;
}

static void register_key(bs_key key) {
  static UInt32 last_id;
  registration new = {.key = key, .id = ++last_id};
  EventHotKeyID id = {signature, new.id};
  OSStatus e = RegisterEventHotKey(key.code, carbon_modifiers(key.mods), id, GetEventDispatcherTarget(), 0, &new.ref);
  if (e == noErr) registered[registered_count++] = new;
  else NSLog(@"Can't register the hotkey with key code %d: error %d", key.code, (int)e);
}

// Leaves the keys alone that stay, so that no press of them slips through to an app in between.
static void apply(void) {
  bs_key *keys;
  size_t count = bs_keys_copy(&keys);
  size_t kept = 0;
  for (size_t i = 0; i < registered_count; i++) {
    if (has_key(keys, count, registered[i].key)) registered[kept++] = registered[i];
    else UnregisterEventHotKey(registered[i].ref);
  }
  registered_count = kept;
  registered = realloc(registered, (kept + count + 1) * sizeof *registered);
  if (!registered) abort();
  for (size_t i = 0; i < count; i++) {
    if (!is_registered(keys[i])) register_key(keys[i]);
  }
  free(keys);
}

void bs_hotkeys_start(void) {
  EventTypeSpec pressed = {kEventClassKeyboard, kEventHotKeyPressed};
  InstallEventHandler(GetEventDispatcherTarget(), on_hotkey, 1, &pressed, NULL, NULL);
}

void bs_set_hotkeys(const uint8_t *wire, size_t len) {
  size_t count = len / 4;
  bs_key *keys = calloc(count + 1, sizeof *keys);
  if (!keys) abort();
  for (size_t i = 0; i < count; i++) {
    const uint8_t *at = wire + i * 4;
    keys[i] = (bs_key){(uint16_t)(at[0] | at[1] << 8), at[2]};
  }
  bs_keys_replace(keys, count);
  free(keys);
  dispatch_async(dispatch_get_main_queue(), ^{ apply(); });
}

bool bs_secure_input(void) { return IsSecureEventInputEnabled(); }
