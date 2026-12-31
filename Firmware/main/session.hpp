#pragma once

#include "wire.hpp"

namespace nearby {
using Handle = std::uint16_t;
using Subscription = std::uint32_t;
using Microseconds = std::int64_t;

// Only the NimBLE host changes this state. A wakeup carries the subscription
// it was scheduled for. A reused connection handle cannot revive old work.
class Session {
public:
    [[nodiscard]] bool can_advertise(bool controller_active) const {
        return !peer_ && !claimed_ && !controller_active;
    }

    // The controller can go idle before the host receives CONNECT.
    void advertising_started() { claimed_ = true; }
    void advertising_ended() { claimed_ = false; }

    void connect(Handle handle) {
        advertising_ended();
        peer_ = handle;
        subscribed_ = false;
        ++connection_;
    }

    void reset() {
        peer_.reset();
        advertising_ended();
        subscribed_ = false;
    }

    [[nodiscard]] bool owns(Handle handle) const { return peer_ == handle; }
    [[nodiscard]] unsigned connection() const { return connection_; }
    [[nodiscard]] Subscription subscription() const { return subscription_; }
    [[nodiscard]] bool subscribed() const { return subscribed_; }

    [[nodiscard]] bool subscribe(Handle handle, bool enable) {
        if (!owns(handle) || enable == subscribed_) {
            return false;
        }
        subscribed_ = enable;
        if (enable) {
            ++subscription_;
            index_ = 0;
            due_.reset();
        }
        return true;
    }

    [[nodiscard]] bool first_pending() const { return subscribed_ && !due_; }

    [[nodiscard]] std::optional<Microseconds> deadline() const {
        return subscribed_ ? due_ : std::nullopt;
    }

    struct Reading {
        Handle handle;
        std::uint16_t bpm;
    };

    [[nodiscard]] std::optional<Reading> take(Subscription ticket, Microseconds now) {
        if (!subscribed_ || ticket != subscription_ || (due_ && now < *due_)) {
            return std::nullopt;
        }
        constexpr std::array<std::uint16_t, 8> cycle{72, 73, 73, 75, 76, 74, 71, 70};
        const auto bpm = cycle[index_];
        index_ = (index_ + 1) % cycle.size();
        // No catch-up burst after a late wake or failed submission.
        due_ = now + 1'000'000;
        return Reading{*peer_, bpm};
    }

private:
    std::optional<Handle> peer_;
    bool claimed_{};
    unsigned connection_{};
    bool subscribed_{};
    Subscription subscription_{};
    std::size_t index_{};
    std::optional<Microseconds> due_;
};

class Light {
public:
    enum class Result { applied, wrong_length, wrong_value, output_failed };

    [[nodiscard]] bool confirmed() const { return confirmed_; }

    [[nodiscard]] Result write(std::span<const std::uint8_t> bytes, auto set_output) {
        if (bytes.size() != 1) {
            return Result::wrong_length;
        }
        const auto value = led(bytes);
        if (!value) {
            return Result::wrong_value;
        }
        return apply(*value != 0, set_output);
    }

    [[nodiscard]] Result off(auto set_output) { return apply(false, set_output); }

private:
    [[nodiscard]] Result apply(bool on, auto set_output) {
        if (!set_output(on)) {
            return Result::output_failed;
        }
        confirmed_ = on;
        return Result::applied;
    }

    bool confirmed_{};
};
}  // namespace nearby
