#pragma once

#include <array>
#include <cstdint>
#include <optional>
#include <span>

namespace nearby {
struct Measurement {
    std::array<std::uint8_t, 3> bytes;
    std::uint16_t length;
};

// Bit zero selects the width. The other flags stay clear for this synthetic source.
[[nodiscard]] constexpr Measurement encode(std::uint16_t bpm) {
    const bool wide = bpm > 255;
    return {{static_cast<std::uint8_t>(wide), static_cast<std::uint8_t>(bpm),
             static_cast<std::uint8_t>(bpm >> 8)}, static_cast<std::uint16_t>(wide ? 3 : 2)};
}

[[nodiscard]] constexpr std::optional<unsigned> led(std::uint8_t byte) {
    if (byte > 1) {
        return std::nullopt;
    }
    return byte;
}

[[nodiscard]] constexpr std::optional<unsigned> led(std::span<const std::uint8_t> payload) {
    if (payload.size() != 1) {
        return std::nullopt;
    }
    return led(payload.front());
}
}  // namespace nearby
