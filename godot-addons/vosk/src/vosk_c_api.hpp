#pragma once

// Vosk's C API declares structs named VoskModel / VoskRecognizer. Our GDExtension
// classes use the same user-facing names, so wrap the C header in a namespace to
// keep the two type families apart without touching the vendored header.
namespace vosk_c {
extern "C" {
#include "vosk_api.h"
}
} // namespace vosk_c
