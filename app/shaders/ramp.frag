#version 460 core
#include <flutter/runtime_effect.glsl>

precision highp float;

// Nearly every light has no more. Without a graphics chip, eight take three times as long for the whole picture.
#define MOST 3
#include "ramp.glsl"
