#include "board.hpp"

#include <driver/gpio.h>
#include <esp_random.h>
#include <freertos/FreeRTOS.h>
#include <freertos/task.h>
#include <nvs.h>

namespace board {
namespace {
constexpr auto user_led = GPIO_NUM_15;
constexpr auto antenna_enable = GPIO_NUM_3;
constexpr auto antenna_select = GPIO_NUM_14;
constexpr char key[] = "address_v1";

bool valid_static_address(const Address& address) {
    // NimBLE stores the most significant byte last. The 46 random bits
    // must contain at least one zero and one one.
    if ((address.back() & 0xc0) != 0xc0) {
        return false;
    }
    return address != Address{0, 0, 0, 0, 0, 0xc0} &&
           address != Address{0xff, 0xff, 0xff, 0xff, 0xff, 0xff};
}

esp_err_t read_or_create(nvs_handle_t store, Address& address) {
    std::size_t size = address.size();
    const auto read = nvs_get_blob(store, key, address.data(), &size);
    if (read == ESP_OK) {
        return size == address.size() && valid_static_address(address) ? ESP_OK : ESP_ERR_INVALID_STATE;
    }
    if (read != ESP_ERR_NVS_NOT_FOUND) {
        return read;
    }

    esp_fill_random(address.data(), address.size());
    address.back() |= 0xc0;
    if (!valid_static_address(address)) {
        return ESP_ERR_INVALID_STATE;
    }
    const auto write = nvs_set_blob(store, key, address.data(), address.size());
    if (write != ESP_OK) {
        return write;
    }
    return nvs_commit(store);
}
}  // namespace

esp_err_t set_led(bool on) {
    return gpio_set_level(user_led, on ? 0 : 1);
}

void initialize_pins() {
    // Preload the inactive level before enabling the active-low output.
    ESP_ERROR_CHECK(set_led(false));
    ESP_ERROR_CHECK(gpio_set_direction(user_led, GPIO_MODE_OUTPUT));
    ESP_ERROR_CHECK(gpio_set_level(antenna_enable, 0));
    ESP_ERROR_CHECK(gpio_set_direction(antenna_enable, GPIO_MODE_OUTPUT));
    vTaskDelay(pdMS_TO_TICKS(100));
    ESP_ERROR_CHECK(gpio_set_level(antenna_select, 0));
    ESP_ERROR_CHECK(gpio_set_direction(antenna_select, GPIO_MODE_OUTPUT));
}

esp_err_t load_identity(Address& address) {
    nvs_handle_t store{};
    const auto open = nvs_open("nearby", NVS_READWRITE, &store);
    if (open != ESP_OK) {
        return open;
    }
    const auto result = read_or_create(store, address);
    nvs_close(store);
    return result;
}
}  // namespace board
