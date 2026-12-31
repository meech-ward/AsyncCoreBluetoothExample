// Verify the exact build before asking the browser for access to a USB port.
async function load(path, expected) {
  const response = await fetch(new URL(path, import.meta.url), { cache: "no-cache" });
  if (!response.ok) throw new Error("Download failed");
  const data = new Uint8Array(await response.arrayBuffer());
  const hash = await crypto.subtle.digest("SHA-256", data);
  const hex = Array.from(new Uint8Array(hash), b => b.toString(16).padStart(2, "0")).join("");
  if (hex !== expected) throw new Error("Unexpected file contents");
  return data;
}

const json = bytes => JSON.parse(new TextDecoder().decode(bytes));

export async function firmware() {
  const { files } = json(await load("checksums.json", "CHECKSUM_DIGEST"));
  const manifest = json(await load("manifest.json", files["manifest.json"]));
  const [build] = manifest.builds;
  if (build.chipFamily !== "ESP32-C6") throw new Error("Unexpected target");
  return Promise.all(build.parts.map(async ({ path, offset }) => ({
    data: await load(path, files[path]), address: offset
  })));
}
