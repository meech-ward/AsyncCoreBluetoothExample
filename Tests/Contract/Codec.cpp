#include "wire.hpp"

#include <cstdio>
#include <iostream>
#include <iterator>
#include <string_view>
#include <vector>

// Keep packet bytes on stdin/stdout. The host test uses the same functions as NimBLE.
int main(int argc, char** argv) {
    if (argc != 2) {
        return 1;
    }
    const std::string_view command{argv[1]};
    if (command == "measure") {
        unsigned bpm{};
        if (!(std::cin >> bpm) || bpm > 65535) {
            return 1;
        }
        const auto packet = nearby::encode(static_cast<std::uint16_t>(bpm));
        if (packet.length > packet.bytes.size()) {
            return 1;
        }
        return std::fwrite(packet.bytes.data(), 1, packet.length, stdout) == packet.length ? 0 : 1;
    }
    if (command == "led") {
        const std::vector<std::uint8_t> bytes{std::istreambuf_iterator<char>{std::cin}, {}};
        const auto requested = nearby::led(bytes);
        if (requested) {
            std::cout << *requested;
        } else {
            std::cout << "null";
        }
        return 0;
    }
    return 1;
}
