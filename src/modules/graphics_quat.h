#pragma once
// The Quat class (quaternion rotations).
#include "value.h"
#include "platform/geometry.h"

// Builds a Quat instance (the native class) from a Quat of the engine.
Value make_quat_instance(Quat q);
// Reads a Quat instance back as a Quat of the engine; throws when it is not a Quat.
Quat quat_from_instance(const Value& v, const char* fn);
// Registers the quat, quat_axis and quat_euler factories in the graphics module.
void register_quat(Value& m);
