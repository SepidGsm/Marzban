import json
import sys
import types
from pathlib import Path
from urllib.parse import parse_qs, urlsplit

# Import the share-link module without starting the full Marzban/Xray service.
APP_DIR = Path(__file__).resolve().parents[1] / "app"
app_package = types.ModuleType("app")
app_package.__path__ = [str(APP_DIR)]
app_package.scheduler = types.SimpleNamespace(
    scheduled_job=lambda *args, **kwargs: (lambda function: function)
)
sys.modules.setdefault("app", app_package)
xray_package = types.ModuleType("app.xray")
xray_package.__path__ = [str(APP_DIR / "xray")]
sys.modules.setdefault("app.xray", xray_package)
subscription_package = types.ModuleType("app.subscription")
subscription_package.__path__ = [str(APP_DIR / "subscription")]
sys.modules.setdefault("app.subscription", subscription_package)

from app.subscription.v2ray import V2rayJsonConfig, V2rayShareLink
from app.xray.xhttp import parse_xhttp_extra


DOWNLOAD_SETTINGS = {
    "address": "download.example.test",
    "port": 8443,
    "network": "xhttp",
    "security": "tls",
    "tlsSettings": {
        "serverName": "sni.example.test",
        "alpn": ["h2", "http/1.1"],
        "fingerprint": "chrome",
    },
    "xhttpSettings": {
        "path": "/download",
        "host": "download-host.example.test",
        "mode": "auto",
    },
}


def extra_from_link(link):
    return json.loads(parse_qs(urlsplit(link).query)["extra"][0])


def test_xhttp_extra_accepts_object_or_json_text():
    raw = {"downloadSettings": DOWNLOAD_SETTINGS}
    assert parse_xhttp_extra(raw, "test-inbound") == raw
    assert parse_xhttp_extra(json.dumps(raw), "test-inbound") == raw


def test_xhttp_extra_rejects_invalid_json_shape():
    for raw in ("not-json", ["downloadSettings"]):
        try:
            parse_xhttp_extra(raw, "test-inbound")
        except ValueError as exc:
            assert "JSON object" in str(exc)
        else:
            raise AssertionError("invalid XHTTP extra was accepted")


def test_xhttp_extra_rejects_invalid_download_settings():
    invalid_download_settings = [
        {**DOWNLOAD_SETTINGS, "port": 70000},
        {**DOWNLOAD_SETTINGS, "network": "tcp"},
        {**DOWNLOAD_SETTINGS, "security": "none"},
        {**DOWNLOAD_SETTINGS, "xhttpSettings": []},
    ]
    for download_settings in invalid_download_settings:
        try:
            parse_xhttp_extra(
                {"downloadSettings": download_settings}, "test-inbound"
            )
        except ValueError:
            continue
        raise AssertionError("invalid downloadSettings was accepted")


def test_vless_xhttp_link_without_download_keeps_legacy_extra():
    link = V2rayShareLink.vless(
        "sample", "upload.example.test", 443,
        "11111111-1111-4111-8111-111111111111", net="xhttp",
    )

    extra = extra_from_link(link)
    assert extra["scMaxEachPostBytes"] == 1000000
    assert extra["xPaddingBytes"] == "100-1000"
    assert "downloadSettings" not in extra


def test_vless_xhttp_link_url_encodes_download_and_preserves_extra_fields():
    link = V2rayShareLink.vless(
        "sample", "upload.example.test", 443,
        "11111111-1111-4111-8111-111111111111", net="xhttp",
        extra_settings={
            "downloadSettings": DOWNLOAD_SETTINGS,
            "customOption": {"enabled": True},
        },
    )

    extra = extra_from_link(link)
    assert extra["downloadSettings"] == DOWNLOAD_SETTINGS
    assert extra["customOption"] == {"enabled": True}
    assert "downloadSettings" in urlsplit(link).query


def test_link_builder_uses_inbound_download_settings():
    inbound = {
        "protocol": "vless",
        "network": "xhttp",
        "path": "/upload",
        "port": 443,
        "tls": "tls",
        "header_type": "",
        "host": "upload.example.test",
        "xhttp_extra": {"downloadSettings": DOWNLOAD_SETTINGS},
    }
    settings = {"id": "11111111-1111-4111-8111-111111111111", "flow": ""}
    links = V2rayShareLink()
    links.add("sample", "upload.example.test", inbound, settings)

    assert extra_from_link(links.render()[0])["downloadSettings"] == DOWNLOAD_SETTINGS


def test_v2ray_json_subscription_stream_settings_include_download_extra():
    generator = V2rayJsonConfig()
    stream_settings = generator.make_stream_setting(
        net="xhttp",
        tls="tls",
        sni="upload.example.test",
        xhttp_extra={"downloadSettings": DOWNLOAD_SETTINGS},
    )

    assert stream_settings["xhttpSettings"]["extra"]["downloadSettings"] == DOWNLOAD_SETTINGS


def test_v2ray_json_config_builder_uses_inbound_download_settings():
    inbound = {
        "protocol": "vless",
        "network": "xhttp",
        "path": "/upload",
        "port": 443,
        "tls": "tls",
        "header_type": "",
        "host": "upload.example.test",
        "sni": "upload.example.test",
        "alpn": None,
        "fragment_setting": None,
        "noise_setting": None,
        "xhttp_extra": {"downloadSettings": DOWNLOAD_SETTINGS},
    }
    settings = {"id": "11111111-1111-4111-8111-111111111111", "flow": ""}
    config = V2rayJsonConfig()
    config.add("sample", "upload.example.test", inbound, settings)

    generated = json.loads(config.render())
    stream_settings = generated[0]["outbounds"][0]["streamSettings"]
    assert stream_settings["xhttpSettings"]["extra"]["downloadSettings"] == DOWNLOAD_SETTINGS
