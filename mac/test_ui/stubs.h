#pragma once
#import <Foundation/Foundation.h>

// Waits for an event, written as "kind a b text".
size_t bs_test_next_event(uint8_t *out, size_t cap);
// All events so far, without waiting.
NSArray<NSString *> *bs_test_take_events(void);
void bs_test_log(const uint8_t *text, size_t len);
