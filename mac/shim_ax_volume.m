// The volume of the default output device.
#include "shim_ax.h"
#include <AudioToolbox/AudioToolbox.h>
#include <CoreAudio/CoreAudio.h>
#include <math.h>

BS_LINK(CoreAudio);

static AudioObjectPropertyAddress address(AudioObjectPropertySelector selector, AudioObjectPropertyScope scope) {
  return (AudioObjectPropertyAddress){selector, scope, kAudioObjectPropertyElementMain};
}

static AudioObjectID output_device(void) {
  AudioObjectPropertyAddress at = address(kAudioHardwarePropertyDefaultOutputDevice, kAudioObjectPropertyScopeGlobal);
  AudioObjectID device = kAudioObjectUnknown;
  UInt32 size = sizeof device;
  OSStatus e = AudioObjectGetPropertyData(kAudioObjectSystemObject, &at, 0, NULL, &size, &device);
  return e == noErr ? device : kAudioObjectUnknown;
}

static bool get(AudioObjectPropertySelector selector, void *out, UInt32 size) {
  AudioObjectID device = output_device();
  AudioObjectPropertyAddress at = address(selector, kAudioObjectPropertyScopeOutput);
  if (device == kAudioObjectUnknown || !AudioObjectHasProperty(device, &at)) return false;
  return AudioObjectGetPropertyData(device, &at, 0, NULL, &size, out) == noErr;
}

static void set(AudioObjectPropertySelector selector, const void *value, UInt32 size) {
  AudioObjectID device = output_device();
  AudioObjectPropertyAddress at = address(selector, kAudioObjectPropertyScopeOutput);
  Boolean settable = false;
  if (device == kAudioObjectUnknown || !AudioObjectHasProperty(device, &at)) return;
  if (AudioObjectIsPropertySettable(device, &at, &settable) != noErr || !settable) return;
  AudioObjectSetPropertyData(device, &at, 0, NULL, size, value);
}

double bs_volume_level(void) {
  Float32 level = 0;
  return get(kAudioHardwareServiceDeviceProperty_VirtualMainVolume, &level, sizeof level) ? level : -1;
}

bool bs_volume_muted(void) {
  UInt32 muted = 0;
  return get(kAudioDevicePropertyMute, &muted, sizeof muted) && muted != 0;
}

static void set_muted(bool on) {
  UInt32 muted = on;
  set(kAudioDevicePropertyMute, &muted, sizeof muted);
}

static void set_level(double level) {
  Float32 v = (Float32)fmin(fmax(level, 0), 1);
  set(kAudioHardwareServiceDeviceProperty_VirtualMainVolume, &v, sizeof v);
  set_muted(v == 0);
}

static void step_level(double by) {
  double level = bs_volume_level();
  if (level >= 0) set_level(level + by);
}

void bs_volume_change(int32_t kind, int32_t percent) {
  enum { UP, DOWN, MUTE_TOGGLE, MUTE_ON, MUTE_OFF, SET };
  const double one_key_press = 1.0 / 16;
  switch (kind) {
    case UP: step_level(one_key_press); return;
    case DOWN: step_level(-one_key_press); return;
    case MUTE_TOGGLE: set_muted(!bs_volume_muted()); return;
    case MUTE_ON: set_muted(true); return;
    case MUTE_OFF: set_muted(false); return;
    case SET: set_level(percent / 100.0); return;
  }
}
