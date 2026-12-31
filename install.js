import { firmware } from "./firmware.js";

const title = document.querySelector("#state");
const detail = document.querySelector("#detail");
const hint = document.querySelector("#hint");
const primary = document.querySelector("#primary");
const cancel = document.querySelector("#cancel");
const progress = document.querySelector("progress");

function show(heading, description, note, action, label) {
  title.textContent = heading;
  detail.textContent = description;
  hint.textContent = note;
  progress.hidden = true;
  cancel.hidden = true;
  primary.hidden = !action;
  primary.textContent = label || "";
  primary.setAttribute("aria-label", label || "");
  primary.onclick = action || null;
}

function ready(message = "Plug in your board", note = "Connecting restarts the board. You’ll confirm before writing.") {
  show(message, "Use a USB data cable. Select the board’s serial port in the browser prompt.",
       note, connect, "Connect board");
}

let tool, parts, connection;

async function close() {
  const current = connection;
  if (!current) return true;
  connection = undefined;
  let reset = false;
  try {
    if (current.loader.chip) {
      await current.loader.after();
      reset = true;
    }
  } catch {
    // Some boards leave USB as they reboot.
  } finally {
    await current.transport.disconnect().catch(() => {});
  }
  return reset;
}

async function disconnect() {
  show("Disconnecting…", "Giving the USB port back to your computer.", "");
  await close();
  ready("Board disconnected", "No firmware was written.");
}

async function connect() {
  let current;
  show("Select your USB port", "Close any serial monitor using the board.", "You can cancel in the browser prompt.");
  try {
    const port = await navigator.serial.requestPort({
      filters: [{ usbVendorId: tool.ESPRESSIF_VID, usbProductId: tool.USB_JTAG_SERIAL_PID }]
    });
    show("Checking the board…", "Keep the USB cable connected.", "Checking the chip and flash capacity.");
    const transport = new tool.Transport(port);
    const loader = new tool.ESPLoader({ transport, baudrate: 115200 });
    current = { loader, transport, port };
    connection = current;
    await loader.main();
    // An unplug can let the user start a new connection while this one finishes.
    if (current !== connection) return;
    const chip = loader.chip.CHIP_NAME;
    const size = chip === "ESP32-C6" && !loader.secureDownloadMode ? await loader.detectFlashSize() : null;
    if (current !== connection) return;
    if (chip !== "ESP32-C6" || size !== "4MB") {
      await close();
      return ready("Use a 4 MB XIAO ESP32-C6", "No write. Detected " + chip + (size ? " with " + size + " flash." : "."));
    }
    show("ESP32-C6 with 4 MB detected", "Confirm the board is a spare Seeed Studio XIAO ESP32-C6. Installing replaces its bootloader, partition table and app.",
         "Back up anything you need first. The installer skips a full erase.", install, "Install Nearby");
    cancel.hidden = false;
    cancel.onclick = disconnect;
  } catch (error) {
    if (current !== connection) return;
    await close();
    if (!current && error.name === "NotFoundError") return ready("No board selected");
    ready("Couldn’t connect", "Close other serial apps, unplug the board and try again. No firmware was written.");
  }
}

async function install() {
  if (!connection || connection.writing) return;
  const current = connection;
  current.writing = true;
  show("Installing Nearby…", "Keep the board plugged in and this tab open.", "Writing and verifying three files.");
  progress.hidden = false;
  progress.value = 0;
  const total = parts.reduce((sum, file) => sum + file.data.length, 0);
  try {
    await current.loader.writeFlash({
      fileArray: parts, flashMode: "keep", flashFreq: "keep", flashSize: "keep",
      eraseAll: false, compress: true,
      reportProgress(index, written) {
        const prior = parts.slice(0, index).reduce((sum, file) => sum + file.data.length, 0);
        progress.value = Math.min(99, Math.floor(100 * (prior + written) / total));
      }
    });
  } catch {
    await close();
    return ready("Installation incomplete", "The board may be partially written. Reconnect it and repeat the full installation.");
  }
  const reset = await close();
  show("Nearby installed", "In the Swift app, start scanning and select NimBLE_GATT.",
       reset ? "If it doesn’t appear, unplug the board and plug it back in." : "Unplug the board and plug it back in to start Nearby.",
       connect, "Connect another board");
}

async function start() {
  if (!window.isSecureContext || !navigator.serial?.requestPort) {
    show("Open this page in desktop Chrome or Edge", "This browser can’t connect over Web Serial here.",
         "You can also build the firmware from source.");
    return;
  }
  navigator.serial.addEventListener("disconnect", event => {
    if (!connection || event.target !== connection.port || connection.writing) return;
    void close();
    ready("Board disconnected", "No firmware was written. Reconnect the board to try again.");
  });
  try {
    [tool, parts] = await Promise.all([import("./esptool.js"), firmware()]);
    ready();
  } catch {
    show("Couldn’t verify the installer", "Check your connection and reload the page.",
         "No USB access requested.", () => location.reload(), "Reload");
  }
}

start();
