# XHTTP Download Settings backport for Marzban 0.8.4

This branch adds client-side XHTTP download settings to Marzban `v0.8.4` VLESS share links and V2Ray JSON subscriptions. It reads the settings from the corresponding Xray inbound and does not add a database migration or dashboard form.

## Install or update

First install Marzban 0.8.4 with the official installer. For an existing installation, run this single command as root. It pulls the published image from GitHub Container Registry, updates only the Marzban service, and saves a timestamped Compose backup.

```bash
sudo bash -c "$(curl -fsSL https://raw.githubusercontent.com/SepidGsm/Marzban/xhttp-download-settings-v0.8.4/marzban-xhttp.sh)" @ install
```

Re-run the same command to update the backport. For a fresh server, install Marzban `v0.8.4` with the [official installer](https://github.com/Gozargah/Marzban-scripts) (add `--version v0.8.4` to its `install` command), then run the command above. The script supports the official installer's default app name (`marzban`) and uses `APP_NAME` when a custom name was configured. It refuses to replace a running version other than 0.8.4.

The installer does not enable `downloadSettings` automatically. Configure it for the desired Xray inbound as shown below.

## Configuration

Place `downloadSettings` inside `streamSettings.xhttpSettings.extra` in the Xray configuration. Upload and download transport settings are independent; set the download endpoint values for your own deployment.

```json
{
  "streamSettings": {
    "network": "xhttp",
    "xhttpSettings": {
      "path": "/upload-path",
      "mode": "auto",
      "extra": {
        "xPaddingBytes": "100-1000",
        "downloadSettings": {
          "address": "download.example.test",
          "port": 443,
          "network": "xhttp",
          "security": "tls",
          "tlsSettings": {
            "serverName": "download.example.test",
            "alpn": ["h2", "http/1.1"],
            "fingerprint": "chrome"
          },
          "xhttpSettings": {
            "path": "/download-path",
            "host": "download.example.test",
            "mode": "auto"
          }
        }
      }
    }
  }
}
```

`downloadSettings.address`, `port`, `network`, `security`, and `xhttpSettings` are validated when Marzban loads its Xray configuration. Other XHTTP `extra` members are preserved in generated links. When `downloadSettings` is absent, the generated VLESS link keeps the existing behavior.

## Tests

Run the focused tests with:

```bash
python -m pytest -q tests/test_xhttp_download_settings.py
```
