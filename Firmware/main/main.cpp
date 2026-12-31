#include "board.hpp"
#include "session.hpp"

#include <esp_app_desc.h>
#include <esp_random.h>
#include <esp_timer.h>
#include <freertos/FreeRTOS.h>
#include <freertos/queue.h>
#include <host/ble_hs.h>
#include <host/ble_hs_id.h>
#include <nimble/nimble_port.h>
#include <nimble/nimble_port_freertos.h>
#include <nvs_flash.h>
#include <services/gap/ble_svc_gap.h>
#include <services/gatt/ble_svc_gatt.h>

#include <cstdio>
#include <string_view>

namespace {
using nearby::Handle;
using Result = nearby::Light::Result;

static_assert(CONFIG_BT_NIMBLE_MAX_CONNECTIONS == 1);
#ifdef CONFIG_BT_NIMBLE_ENABLE_CONN_REATTEMPT
#error "Only the application may restart advertising"
#endif

constexpr char name[] = "NimBLE_GATT";
constexpr ble_uuid16_t heart = BLE_UUID16_INIT(0x180d);
constexpr ble_uuid16_t measurement = BLE_UUID16_INIT(0x2a37);
constexpr ble_uuid16_t automation = BLE_UUID16_INIT(0x1815);
// 00001525-1212-EFDE-1523-785FEABCD123 in NimBLE byte order.
constexpr ble_uuid128_t control = BLE_UUID128_INIT(
    0x23, 0xd1, 0xbc, 0xea, 0x5f, 0x78, 0x23, 0x15,
    0xde, 0xef, 0x12, 0x12, 0x25, 0x15, 0x00, 0x00);

board::Address address{};
Handle heart_handle{}, led_handle{};
nearby::Session session;
nearby::Light light;
bool retry_off{};
std::optional<Handle> failed_setup;
ble_npl_callout advertise_timer{}, sample_timer{};
ble_npl_event first_reading{};
nearby::Subscription first_ticket{};
std::optional<nearby::Subscription> timer_ticket;

// The console can block. Send it only small snapshots, never live BLE objects.
struct Report {
    const char* event;
    std::int64_t us;
    unsigned connection, stream, submitted, failed, lost;
    bool subscribed, led;
    int rc, value, length;
};
QueueHandle_t reports;
unsigned submitted{}, failed{}, lost{};

void record(const char* event, int rc = 0, int value = -1, int length = -1) {
    const Report row{event, esp_timer_get_time(), session.connection(), session.subscription(),
                     submitted, failed, lost, session.subscribed(), light.confirmed(), rc, value, length};
    if (xQueueSend(reports, &row, 0) != pdTRUE) {
        ++lost;
    }
}

bool set_output(bool on) {
    return board::set_led(on) == ESP_OK;
}

void switch_off() {
    retry_off = light.off(set_output) != Result::applied;
    if (retry_off) {
        record("off_failed", BLE_ATT_ERR_UNLIKELY);
    }
}

int write_led(Handle peer, Handle attribute, ble_gatt_access_ctxt* context, void*) {
    const auto length = OS_MBUF_PKTLEN(context->om);
    const auto finish = [length](int rc, int value = -1) {
        record("write", rc, value, length);
        return rc;
    };
    if (!session.owns(peer) || attribute != led_handle || context->op != BLE_GATT_ACCESS_OP_WRITE_CHR) {
        return finish(BLE_ATT_ERR_WRITE_NOT_PERMITTED);
    }
    if (length != 1) {
        return finish(BLE_ATT_ERR_INVALID_ATTR_VALUE_LEN);
    }
    std::array<std::uint8_t, 1> bytes{};
    if (os_mbuf_copydata(context->om, 0, 1, bytes.data()) != 0) {
        return finish(BLE_ATT_ERR_UNLIKELY);
    }
    switch (light.write(bytes, set_output)) {
        case Result::applied:       return finish(0, bytes[0]);
        case Result::wrong_length:  return finish(BLE_ATT_ERR_INVALID_ATTR_VALUE_LEN);
        case Result::wrong_value:   return finish(BLE_ATT_ERR_VALUE_NOT_ALLOWED, bytes[0]);
        case Result::output_failed: return finish(BLE_ATT_ERR_UNLIKELY, bytes[0]);
    }
    return finish(BLE_ATT_ERR_UNLIKELY);
}

constexpr ble_gatt_chr_def field(const ble_uuid_t& id, Handle& handle, std::uint16_t flags) {
    ble_gatt_chr_def result{};
    result.uuid = &id;
    result.access_cb = write_led;
    result.flags = flags;
    result.val_handle = &handle;
    return result;
}

constexpr ble_gatt_chr_def readings[]{field(measurement.u, heart_handle, BLE_GATT_CHR_F_NOTIFY), {}};
constexpr ble_gatt_chr_def controls[]{field(control.u, led_handle, BLE_GATT_CHR_F_WRITE), {}};
constexpr ble_gatt_svc_def services[]{
    {.type = BLE_GATT_SVC_TYPE_PRIMARY, .uuid = &heart.u, .includes = nullptr, .characteristics = readings},
    {.type = BLE_GATT_SVC_TYPE_PRIMARY, .uuid = &automation.u, .includes = nullptr, .characteristics = controls},
    {}
};

void arm(ble_npl_callout& timer, std::uint32_t ms) {
    ESP_ERROR_CHECK(ble_npl_callout_reset(&timer, ble_npl_time_ms_to_ticks32(ms)));
}

void post_first() {
    // Never relabel a queued event. A stale event will post a fresh one.
    if (session.first_pending() && !ble_npl_event_is_queued(&first_reading)) {
        first_ticket = session.subscription();
        ble_npl_eventq_put(nimble_port_get_dflt_eventq(), &first_reading);
    }
}

void publish(nearby::Subscription ticket) {
    if (const auto reading = session.take(ticket, esp_timer_get_time())) {
        const auto packet = nearby::encode(reading->bpm);
        auto* buffer = ble_hs_mbuf_from_flat(packet.bytes.data(), packet.length);
        // NimBLE consumes the buffer on every return path.
        const int rc = buffer ? ble_gatts_notify_custom(reading->handle, heart_handle, buffer)
                              : BLE_HS_ENOMEM;
        if (rc == 0) {
            ++submitted;
        } else {
            ++failed;
        }
        record("sample", rc, reading->bpm, packet.length);
    }

    post_first();
    // One old timer may still be in flight. Let it expire with its original
    // ticket, then schedule only the remaining delay for the current stream.
    if (const auto due = session.deadline(); due && !timer_ticket) {
        const auto remaining = *due - esp_timer_get_time();
        timer_ticket = session.subscription();
        arm(sample_timer, remaining > 0 ? (remaining + 999) / 1000 : 1);
    }
}

void on_timer(ble_npl_event*) {
    if (timer_ticket) {
        const auto ticket = *timer_ticket;
        timer_ticket.reset();
        publish(ticket);
    }
}

void on_first(ble_npl_event*) {
    publish(first_ticket);
}

int gap(ble_gap_event* event, void*) {
    switch (event->type) {
        case BLE_GAP_EVENT_CONNECT:
            session.advertising_ended();
            if (event->connect.status == 0) {
                session.connect(event->connect.conn_handle);
                record("connect");
            } else {
                failed_setup = event->connect.conn_handle;
                record("setup_failed", event->connect.status);
                arm(advertise_timer, 50);
            }
            break;
        case BLE_GAP_EVENT_SUBSCRIBE:
            if (event->subscribe.attr_handle == heart_handle &&
                session.subscribe(event->subscribe.conn_handle, event->subscribe.cur_notify)) {
                record(session.subscribed() ? "subscribe" : "unsubscribe");
                post_first();
            }
            break;
        case BLE_GAP_EVENT_DISCONNECT:
            if (session.owns(event->disconnect.conn.conn_handle)) {
                session.reset();
                switch_off();
                record("disconnect", event->disconnect.reason);
                arm(advertise_timer, 50);
            } else if (failed_setup == event->disconnect.conn.conn_handle) {
                failed_setup.reset();
                arm(advertise_timer, 50);
            }
            break;
        case BLE_GAP_EVENT_ADV_COMPLETE:
            session.advertising_ended();
            arm(advertise_timer, 50);
            break;
    }
    return 0;
}

void advertise(ble_npl_event*) {
    if (!ble_hs_synced() || !session.can_advertise(ble_gap_adv_active())) {
        return;
    }
    // A failed CONNECT can be deleted without a DISCONNECT callback.
    if (failed_setup) {
        if (ble_gap_conn_find(*failed_setup, nullptr) != BLE_HS_ENOTCONN) {
            const int rc = ble_gap_terminate(*failed_setup, BLE_ERR_REM_USER_CONN_TERM);
            if (rc != 0 && rc != BLE_HS_EALREADY) {
                record("close_failed", rc);
            }
            arm(advertise_timer, 500);
            return;
        }
        failed_setup.reset();
    }
    if (retry_off) {
        switch_off();
        if (retry_off) {
            arm(advertise_timer, 500);
            return;
        }
    }
    ble_gap_adv_params params{};
    params.conn_mode = BLE_GAP_CONN_MODE_UND;
    params.disc_mode = BLE_GAP_DISC_MODE_GEN;
    params.itvl_min = 80;
    params.itvl_max = 96;
    const auto rc = ble_gap_adv_start(BLE_OWN_ADDR_RANDOM, nullptr, BLE_HS_FOREVER, &params, gap, nullptr);
    if (rc == 0) {
        session.advertising_started();
    } else {
        arm(advertise_timer, 500);
    }
    record("advertise", rc);
}

void reset(int reason) {
    session.reset();
    failed_setup.reset();
    switch_off();
    record("reset", reason);
}

void synced() {
    // Re-establish the same identity and payload after every host reset.
    session.reset();
    failed_setup.reset();
    switch_off();
    ESP_ERROR_CHECK(ble_hs_id_set_rnd(address.data()));
    static constexpr ble_uuid16_t advertised[] = {heart, automation};
    static_assert(3 + 6 + 2 + sizeof(name) - 1 <= 31);
    ble_hs_adv_fields fields{};
    fields.flags = BLE_HS_ADV_F_DISC_GEN | BLE_HS_ADV_F_BREDR_UNSUP;
    fields.uuids16 = advertised;
    fields.num_uuids16 = 2;
    fields.uuids16_is_complete = 1;
    fields.name = reinterpret_cast<const std::uint8_t*>(name);
    fields.name_len = sizeof(name) - 1;
    fields.name_is_complete = 1;
    ESP_ERROR_CHECK(ble_gap_adv_set_fields(&fields));
    record("sync");
    advertise(nullptr);
}

void run_host(void*) {
    nimble_port_run();
    nimble_port_freertos_deinit();
}

void log_reports() {
    const auto* app = esp_app_get_description();
    const auto boot = static_cast<unsigned>(esp_random());
    Report r{};
    while (xQueueReceive(reports, &r, portMAX_DELAY) == pdTRUE) {
        if (std::string_view{r.event} == "sync" || std::string_view{r.event} == "connect") {
            std::printf("NEARBY boot=%08x idf=%s elf=", boot, app->idf_ver);
            for (auto byte : app->app_elf_sha256) {
                std::printf("%02x", static_cast<unsigned>(byte));
            }
            std::puts("");
        }
        std::printf("NEARBY boot=%08x us=%lld event=%s conn=%u stream=%u sub=%d "
                    "rc=%d value=%d len=%d led=%d submitted=%u failed=%u lost=%u\n",
                    boot, static_cast<long long>(r.us), r.event, r.connection, r.stream, r.subscribed,
                    r.rc, r.value, r.length, r.led, r.submitted, r.failed, r.lost);
    }
}
}  // namespace

extern "C" void app_main() {
    board::initialize_pins();
    ESP_ERROR_CHECK(nvs_flash_init());
    ESP_ERROR_CHECK(nimble_port_init());
    ESP_ERROR_CHECK(board::load_identity(address));
    reports = xQueueCreate(12, sizeof(Report));
    ESP_ERROR_CHECK(reports ? ESP_OK : ESP_ERR_NO_MEM);
    ble_svc_gap_init();
    ble_svc_gatt_init();
    ESP_ERROR_CHECK(ble_svc_gap_device_name_set(name));
    ESP_ERROR_CHECK(ble_gatts_count_cfg(services));
    ESP_ERROR_CHECK(ble_gatts_add_svcs(services));
    ble_npl_event_init(&first_reading, on_first, nullptr);
    auto* queue = nimble_port_get_dflt_eventq();
    ESP_ERROR_CHECK(ble_npl_callout_init(&sample_timer, queue, on_timer, nullptr));
    ESP_ERROR_CHECK(ble_npl_callout_init(&advertise_timer, queue, advertise, nullptr));
    ble_hs_cfg.reset_cb = reset;
    ble_hs_cfg.sync_cb = synced;
    nimble_port_freertos_init(run_host);
    log_reports();
}
