#pragma once

#include <esp_err.h>

#include <array>
#include <cstdint>

namespace board {
using Address = std::array<std::uint8_t, 6>;

void initialize_pins();
[[nodiscard]] esp_err_t set_led(bool on);
[[nodiscard]] esp_err_t load_identity(Address& address);
}  // namespace board
