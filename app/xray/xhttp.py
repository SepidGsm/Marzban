import json
from copy import deepcopy


def parse_xhttp_extra(extra, inbound_tag: str) -> dict:
    if not extra:
        return {}
    if isinstance(extra, str):
        try:
            extra = json.loads(extra)
        except json.JSONDecodeError as exc:
            raise ValueError(
                f"extra settings of {inbound_tag} must be a JSON object"
            ) from exc
    if not isinstance(extra, dict):
        raise ValueError(f"extra settings of {inbound_tag} must be a JSON object")

    download_settings = extra.get("downloadSettings")
    if download_settings is not None:
        if not isinstance(download_settings, dict):
            raise ValueError(
                f"downloadSettings of {inbound_tag} must be a JSON object"
            )
        address = download_settings.get("address")
        port = download_settings.get("port")
        if not isinstance(address, str) or not address.strip():
            raise ValueError(
                f"downloadSettings.address of {inbound_tag} must be a non-empty string"
            )
        if isinstance(port, bool) or not isinstance(port, int) or not 1 <= port <= 65535:
            raise ValueError(
                f"downloadSettings.port of {inbound_tag} must be between 1 and 65535"
            )
        if download_settings.get("network") != "xhttp":
            raise ValueError(
                f"downloadSettings.network of {inbound_tag} must be 'xhttp'"
            )
        if download_settings.get("security") not in ("tls", "reality"):
            raise ValueError(
                f"downloadSettings.security of {inbound_tag} must be 'tls' or 'reality'"
            )
        if not isinstance(download_settings.get("xhttpSettings"), dict):
            raise ValueError(
                f"downloadSettings.xhttpSettings of {inbound_tag} must be a JSON object"
            )
        security_settings_key = f"{download_settings['security']}Settings"
        security_settings = download_settings.get(security_settings_key)
        if security_settings is not None and not isinstance(security_settings, dict):
            raise ValueError(
                f"downloadSettings.{security_settings_key} of {inbound_tag} must be a JSON object"
            )

    return deepcopy(extra)
