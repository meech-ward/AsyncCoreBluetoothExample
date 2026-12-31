#include "session.hpp"

#include <cassert>
#include <cstdio>

using nearby::Light;
using nearby::Session;

namespace {
void packets() {
    for (unsigned bpm = 0; bpm <= 65535; ++bpm) {
        const auto packet = nearby::encode(static_cast<std::uint16_t>(bpm));
        assert(packet.length == (bpm < 256 ? 2 : 3));
        assert(packet.bytes[0] == packet.length - 2);
        assert(packet.bytes[1] == bpm % 256);
        assert(packet.bytes[2] == bpm / 256);
    }
    for (unsigned value = 0; value <= 255; ++value) {
        const auto byte = static_cast<std::uint8_t>(value);
        const auto result = nearby::led(byte);
        assert(result.has_value() == (value <= 1));
        assert(!result || *result == value);
        assert(nearby::led(std::span{&byte, 1}) == result);
    }
    std::puts("PASS 65536 heart rates and 256 single-byte commands");
}

void writes() {
    using enum Light::Result;
    Light lamp;
    unsigned calls{};
    bool on{};
    bool allow = true;
    auto gpio = [&](bool level) {
        ++calls;
        assert(lamp.confirmed() == on);
        if (allow) {
            on = level;
        }
        return allow;
    };
    constexpr std::uint8_t high[]{1}, low[]{0}, bad[]{2}, long_value[]{1, 0};
    assert(!lamp.confirmed());
    assert(lamp.write(high, gpio) == applied);
    assert(lamp.confirmed() && on && calls == 1);
    assert(lamp.write({}, gpio) == wrong_length);
    assert(lamp.write(long_value, gpio) == wrong_length);
    assert(lamp.write(bad, gpio) == wrong_value);
    assert(lamp.confirmed() && on && calls == 1);
    allow = false;
    assert(lamp.write(low, gpio) == output_failed);
    assert(lamp.off(gpio) == output_failed);
    assert(lamp.confirmed() && on && calls == 3);
    allow = true;
    assert(lamp.write(low, gpio) == applied);
    assert(!lamp.confirmed() && !on && calls == 4);
    assert(lamp.write(high, gpio) == applied);
    assert(lamp.off(gpio) == applied);
    assert(!lamp.confirmed() && !on && calls == 6);
    std::puts("PASS LED length, values, apply-before-confirm, GPIO failure and forced off");
}

void connections() {
    Session s;
    assert(!s.subscribe(0, true));
    assert(s.can_advertise(false));
    assert(!s.can_advertise(true));
    s.advertising_started();
    assert(!s.can_advertise(false));  // controller stopped, CONNECT pending
    s.advertising_ended();          // setup failed
    assert(s.can_advertise(false));
    s.advertising_started();
    s.connect(0);                   // zero is a valid handle
    assert(!s.can_advertise(false) && s.owns(0) && !s.owns(1));
    assert(!s.subscribe(1, true));
    assert(!s.first_pending() && !s.deadline());
    assert(s.subscribe(0, true));
    assert(!s.subscribe(0, true));
    assert(!s.subscribe(1, false));
    assert(s.subscribed() && s.first_pending());
    s.reset();
    assert(!s.owns(0) && !s.subscribed() && s.can_advertise(false));
    std::puts("PASS pending advertising, failed setup, single peer, zero handle and reset");
}

void cadence() {
    Session s;
    s.connect(4);
    assert(s.subscribe(4, true));
    const auto ticket = s.subscription();
    constexpr unsigned expected[]{72, 73, 73, 75, 76, 74, 71, 70, 72};
    nearby::Microseconds now = 9'000'000'000LL;
    for (auto bpm : expected) {
        const auto sample = s.take(ticket, now);
        assert(sample && sample->handle == 4 && sample->bpm == bpm);
        assert(!s.first_pending() && s.deadline() == now + 1'000'000);
        assert(!s.take(ticket, now));
        assert(!s.take(ticket, now + 999'999));
        now += 1'000'000;
    }
    now += 4'000'000;
    assert(s.take(ticket, now));
    assert(!s.take(ticket, now + 1));
    assert(s.deadline() == now + 1'000'000);
    std::puts("PASS first reading, equal neighbors, exact deadlines, cycle and late wake");
}

void obsolete_work() {
    Session s;
    s.connect(3);
    for (int i = 0; i < 1000; ++i) {
        assert(s.subscribe(3, true));
        const auto first = s.subscription();
        assert(s.subscribe(3, false));
        assert(!s.take(first, 0) && !s.deadline());
        assert(s.subscribe(3, true));
        const auto second = s.subscription();
        const nearby::Microseconds now = i * 10'000'000LL;
        assert(!s.take(first, now));
        const auto fresh = s.take(second, now);
        assert(fresh && fresh->bpm == 72);
        assert(s.subscribe(3, false));
        assert(!s.take(second, now + 1'000'000));
        assert(s.subscribe(3, true));
        const auto third = s.subscription();
        assert(!s.take(second, now + 2'000'000));
        assert(s.take(third, now + 2'000'000));
        s.reset();
        assert(!s.deadline());
        s.connect(3);
        assert(s.subscribe(3, true));
        assert(!s.take(third, now + 4'000'000));
        const auto latest = s.take(s.subscription(), now + 4'000'000);
        assert(latest && latest->bpm == 72);
        assert(!s.take(third, now + 5'000'000));
        assert(s.take(s.subscription(), now + 5'000'000));
        assert(s.subscribe(3, false));
    }
    assert(s.connection() == 1001);
    std::puts("PASS 1000 resubscriptions and reconnects with handle reuse and obsolete wakeups");
}
}  // namespace

int main() {
    packets();
    writes();
    connections();
    cadence();
    obsolete_work();
}
