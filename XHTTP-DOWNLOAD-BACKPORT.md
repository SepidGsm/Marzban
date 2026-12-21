# XHTTP Download Settings backport for Marzban 0.8.4

This branch adds client-side XHTTP download settings to Marzban `v0.8.4` VLESS share links and V2Ray JSON subscriptions. It reads the settings from the corresponding Xray inbound and does not add a database migration or dashboard form.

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
