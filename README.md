# ESP Thread Border Router + Home Assistant Setup

Complete setup guide for using the **ESP Thread Border Router/Zigbee Gateway v1.2** as an OpenThread Border Router with Home Assistant, enabling Matter-over-Thread device commissioning on Android.

## What this solves

When commissioning a Matter-over-Thread device via the HA Android app, you may get:

> **"YOUR DEVICE REQUIRES A THREAD BORDER ROUTER"**

This happens even if your OTBR is configured correctly in HA. The error comes from Google's GMS `SetupDeviceActivity`, which checks Android's Thread Network Credential Store **before** contacting HA's server. If that store is empty, commissioning fails immediately.

There are two separate problems this repo addresses:

1. **ESP firmware boots only when connected to a PC** — `CONFIG_ESP_CONSOLE_USB_SERIAL_JTAG` causes the ESP32-S3 to stall waiting for USB host enumeration. A plain USB charger has no USB host, so the device never fully boots.

2. **Android has no Thread credentials** — Android's credential store must be populated with the OTBR's active dataset TLV so GMS can find it during commissioning.

---

## Hardware

- ESP Thread Border Router / Zigbee Gateway v1.2 (ESP32-S3 host + ESP32-H2 RCP)
- USB-C cable + USB charger for standalone power
- Android phone with HA companion app and Google Play Services

---

## Part 1: Flash the ESP firmware

### Prerequisites

- [ESP-IDF v5.x](https://docs.espressif.com/projects/esp-idf/en/latest/esp32s3/get-started/)
- [esp-thread-br repository](https://github.com/espressif/esp-thread-br)

### Step 1: Configure

Copy `esp-firmware/sdkconfig.defaults` into `esp-thread-br/examples/basic_thread_border_router/` and fill in your WiFi credentials:

```
CONFIG_EXAMPLE_WIFI_SSID="your_wifi_ssid"
CONFIG_EXAMPLE_WIFI_PASSWORD="your_wifi_password"
```

The critical change from the default config is:

```diff
-CONFIG_ESP_CONSOLE_USB_SERIAL_JTAG=y
+CONFIG_ESP_CONSOLE_UART_DEFAULT=y
```

Without this, the device only works when plugged into a PC (USB host). On a plain charger it stalls at boot and never becomes reachable on the network.

Also apply the WiFi reconnect patch so the border router recovers when your AP reboots overnight. Copy `esp-firmware/border_router_launch.c` into `esp-thread-br/examples/common/thread_border_router/src/`, overwriting the original. This adds a `wifi_reconnect_task` that retries the connection every 30 seconds indefinitely after the managed component's built-in retry loop gives up.

### Step 2: Build and flash

```bash
cd esp-thread-br/examples/basic_thread_border_router
rm -f sdkconfig  # force re-read of defaults
idf.py build
idf.py flash
```

### Step 3: Verify

After flashing, the device should appear on your network (default IP from your router's DHCP). The built-in web UI is accessible at `http://<device-ip>`.

The OTBR REST API runs on port 80:

```bash
curl http://<device-ip>/api/v1/node/dataset/active
```

---

## Part 2: Add OTBR to Home Assistant

In HA: **Settings → Integrations → Add Integration → OpenThread Border Router**

Enter the device URL: `http://<device-ip>`

If it doesn't appear in the discovery list, add it manually via the HA REST API:

```bash
HA_URL="https://your-ha-instance"
HA_TOKEN="your-long-lived-access-token"
DEVICE_IP="192.168.1.x"

# Start config flow
FLOW=$(curl -s -X POST "$HA_URL/api/config/config_entries/flow" \
  -H "Authorization: Bearer $HA_TOKEN" \
  -H "Content-Type: application/json" \
  -d '{"handler": "otbr"}')

FLOW_ID=$(echo "$FLOW" | python3 -c "import json,sys; print(json.load(sys.stdin)['flow_id'])")

# Submit URL
curl -s -X POST "$HA_URL/api/config/config_entries/flow/$FLOW_ID" \
  -H "Authorization: Bearer $HA_TOKEN" \
  -H "Content-Type: application/json" \
  -d "{\"url\": \"http://$DEVICE_IP\"}"
```

---

## Part 3: Inject Thread credentials into Android

This is required once per Android device. It stores the OTBR's Thread network credentials in Android's Thread Network Credential Store so that GMS's Matter commissioning flow can find them.

### Get the active dataset TLV

```bash
curl http://<device-ip>/api/v1/node/dataset/active
# Returns JSON with "ActiveDataset" field — that hex string is your TLV
```

Also get the Border Agent ID:
```bash
curl http://<device-ip>/api/v1/node/ba-id
# Returns JSON with "BorderAgentId"
```

### Option A: Use the prebuilt APK (fastest)

The prebuilt APK in `threadcred/prebuilt/threadcred.apk` is hardcoded with the credentials from the original setup. **You must rebuild with your own credentials** (see Option B).

### Option B: Build with your credentials

#### Prerequisites

- Android SDK with build-tools 35 and platform android-35
- Java (any version 8–21)
- `adb` with your phone connected and USB debugging enabled

#### Build and install

```bash
cd threadcred

# Build only
./build.sh <TLV_HEX> <BORDER_AGENT_ID_HEX>

# Build, install, and launch (replace SERIAL with your device's adb serial)
./build.sh <TLV_HEX> <BORDER_AGENT_ID_HEX> <DEVICE_SERIAL>
```

Example:
```bash
./build.sh \
  0e080000000000010000... \
  bd952cfcfd75d197e74448497aa7efd5 \
  R5GL63T8BLV
```

#### If building separately, install and launch manually

```bash
adb -s <DEVICE_SERIAL> install -r out/threadcred.apk
adb -s <DEVICE_SERIAL> shell am start -n io.homeassistant.threadcred/.MainActivity
```

A system dialog will appear on the phone asking permission to store Thread credentials. Tap **Allow**.

#### Verify it worked

```bash
adb -s <DEVICE_SERIAL> logcat -d | grep ThreadCred
# Should show: SUCCESS: Thread credentials added!
```

---

## Part 4: Commission your Matter-over-Thread device

In the HA Android app: **Add Device → Matter → Scan QR code**

GMS will now find the Thread credentials in Android's store and proceed with commissioning.

---

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Device unreachable on USB charger | `CONFIG_ESP_CONSOLE_USB_SERIAL_JTAG=y` stalls boot | Change to `CONFIG_ESP_CONSOLE_UART_DEFAULT=y`, rebuild, reflash |
| "YOUR DEVICE REQUIRES A THREAD BORDER ROUTER" | Android credential store empty | Run ThreadCred app (Part 3) |
| ThreadCred app crashes on launch | Wrong credentials or GMS version mismatch | Rebuild from source with correct TLV/agent ID |
| OTBR not visible in HA discovery | mDNS quirk | Add manually via REST API (see Part 2) |
| Matter commissioning starts but fails mid-way | Unrelated to Thread setup | Check HA matter logs |
| Border router unreachable after AP/router reboots overnight | ESP-IDF's WiFi reconnect gives up after `CONFIG_EXAMPLE_WIFI_CONN_MAX_RETRY` attempts | Fixed in `border_router_launch.c`: `wifi_reconnect_task` keeps retrying every 30s until the AP comes back |

---

## How it works (technical detail)

When the HA Android app initiates Matter commissioning, it calls the GMS Matter API. GMS's `SetupDeviceActivity` intercepts this and checks `ThreadNetworkClient` for stored credentials **before** ever contacting HA's server. If the store is empty, it shows the "requires a Thread Border Router" error.

The ThreadCred app calls `ThreadNetwork.getClient(context).addCredentials(ThreadBorderAgent, ThreadNetworkCredentials)`. This triggers a one-time Android system permission dialog. Once approved, the OTBR's active dataset TLV is stored in Android's Thread Network Credential Store, and future commissioning calls find it there.

The app uses the official `play-services-threadnetwork` API stubs (which delegate to GMS at runtime via Binder IPC) with minimal androidx shim classes to satisfy GMS's internal dependency chain without requiring a full Gradle build.
