#pragma once
#include <stdbool.h>
#include <stdint.h>
typedef void (*ODTouchFrame)(uintptr_t device, int count, int firstID, float x, float y, float x2, float y2);
bool ODStartPad(ODTouchFrame callback);
void ODWatchWholePad(bool enabled);
void ODStopPad(void);
/// Returns -1 on hardware or OS versions without the requested control.
float ODDisplayControl(int control, bool write, float value);
