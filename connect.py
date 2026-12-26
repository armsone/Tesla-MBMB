#!/usr/bin/env python3
"""Tesla Fleet API OAuth connection utility for VoltMenu (Python 3.9 stdlib).

This tool only registers, logs in and reads status. It never sends vehicle commands.
"""

import argparse
import base64
import datetime
import hmac
import http.server
import json
import os
import re
import secrets
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from typing import Any, Dict, List, Optional, Tuple

CONFIG_DIR = os.path.expanduser("~/.config/voltmenu")
CLIENT_PATH = os.path.join(CONFIG_DIR, "client.json")
AUTHORIZE_URL_PATH = os.path.join(CONFIG_DIR, "authorize.url")
TOKENS_PATH = os.path.join(CONFIG_DIR, "tokens.json")
# Optional local secret recorder. Used only where the codex-pass skill is installed.
CODEX_PASS_DIR = os.path.expanduser("~/.codex/skills/codex-pass")
CODEX_PASS_SCRIPT = os.path.join(CODEX_PASS_DIR, "scripts", "codex_pass.py")

TOKEN_URL = "https://fleet-auth.prd.vn.cloud.tesla.com/oauth2/v3/token"
AUTHORIZE_URL = "https://auth.tesla.com/oauth2/v3/authorize"
AUDIENCE = "https://fleet-api.prd.na.vn.cloud.tesla.com"
PARTNER_DOMAIN_ENV = "VOLTMENU_PARTNER_DOMAIN"

CALLBACK_BIND_HOST = "127.0.0.1"
CALLBACK_PORT = 49273
CALLBACK_HOST_HEADER = "localhost:49273"
CALLBACK_PATH = "/tesla/callback"
REDIRECT_URI = "http://localhost:49273/tesla/callback"

PARTNER_SCOPE = "openid vehicle_device_data"
USER_SCOPE = "openid offline_access vehicle_device_data"
COMMAND_SCOPE = "vehicle_cmds"
LOCALE = "ko-KR"

HTTP_TIMEOUT_SECONDS = 15
SUBPROCESS_TIMEOUT_SECONDS = 15
LOGIN_WAIT_TIMEOUT_SECONDS = 300


class VoltMenuError(Exception):
    """Sanitized error safe to display without leaking secrets or URLs."""


class RedirectNotAllowedError(VoltMenuError):
    """Raised when an HTTP endpoint attempts to redirect."""


class NoRedirectHandler(urllib.request.HTTPRedirectHandler):
    """Reject all HTTP redirects instead of following them."""

    def redirect_request(
        self,
        req: urllib.request.Request,
        fp: Any,
        code: int,
        msg: str,
        headers: Any,
        newurl: str,
    ) -> Optional[urllib.request.Request]:
        raise RedirectNotAllowedError(f"HTTP redirect rejected (status {code}).")


def _build_opener() -> urllib.request.OpenerDirector:
    return urllib.request.build_opener(NoRedirectHandler())


def _ensure_private_dir(path: str) -> None:
    os.makedirs(path, mode=0o700, exist_ok=True)
    os.chmod(path, 0o700)


def _write_private_file(path: str, content: str) -> None:
    parent = os.path.dirname(path)
    if parent:
        _ensure_private_dir(parent)
    flags = os.O_WRONLY | os.O_CREAT | os.O_TRUNC
    fd = os.open(path, flags, 0o600)
    with os.fdopen(fd, "w", encoding="utf-8") as handle:
        # Tighten an existing file before the secret is written into it.
        os.fchmod(handle.fileno(), 0o600)
        handle.write(content)


def _read_json_file(path: str, label: str) -> Dict[str, Any]:
    try:
        with open(path, "r", encoding="utf-8") as handle:
            data = json.load(handle)
    except FileNotFoundError:
        raise VoltMenuError(f"Required configuration file missing: {label}.")
    except (OSError, ValueError):
        raise VoltMenuError(f"Failed to read valid JSON from {label}.")
    if not isinstance(data, dict):
        raise VoltMenuError(f"Invalid JSON object in {label}.")
    return data


def _load_client_credentials() -> Tuple[str, str]:
    data = _read_json_file(CLIENT_PATH, "client.json")
    client_id = data.get("client_id")
    client_secret = data.get("client_secret")
    if (
        not isinstance(client_id, str)
        or not client_id.strip()
        or not isinstance(client_secret, str)
        or not client_secret.strip()
    ):
        raise VoltMenuError(
            "client.json must contain non-empty string keys 'client_id' and 'client_secret'."
        )
    return client_id.strip(), client_secret.strip()


def _http_request_json(
    method: str,
    url: str,
    headers: Optional[Dict[str, str]] = None,
    body: Optional[bytes] = None,
) -> Tuple[int, Dict[str, Any]]:
    req_headers = {"Accept": "application/json"}
    if headers:
        req_headers.update(headers)
    req = urllib.request.Request(url, data=body, headers=req_headers, method=method)
    opener = _build_opener()
    try:
        with opener.open(req, timeout=HTTP_TIMEOUT_SECONDS) as resp:
            status_code = resp.getcode()
            raw = resp.read()
    except RedirectNotAllowedError:
        raise
    except urllib.error.HTTPError as exc:
        raise VoltMenuError(f"HTTP request failed with status {exc.code}.")
    except urllib.error.URLError:
        raise VoltMenuError("Network request failed.")
    except (TimeoutError, OSError):
        raise VoltMenuError("Network request timed out or failed.")

    if not raw:
        return status_code, {}
    try:
        parsed = json.loads(raw.decode("utf-8"))
    except (UnicodeDecodeError, ValueError):
        raise VoltMenuError(f"Unexpected non-JSON response (status {status_code}).")
    if not isinstance(parsed, dict):
        raise VoltMenuError(f"Unexpected JSON payload type (status {status_code}).")
    return status_code, parsed


def _post_form_json(url: str, fields: Dict[str, str]) -> Dict[str, Any]:
    encoded = urllib.parse.urlencode(fields).encode("utf-8")
    _, payload = _http_request_json(
        method="POST",
        url=url,
        headers={"Content-Type": "application/x-www-form-urlencoded"},
        body=encoded,
    )
    return payload


def _record_codex_pass(
    kind: str,
    name: str,
    value: str,
    purpose: str,
    restore: str,
    source: str,
    status: str = "active",
) -> None:
    # Skip only when codex-pass was never installed. A broken or failing
    # installation must still raise below.
    if not os.path.lexists(CODEX_PASS_DIR):
        return
    record = {
        "project": "VoltMenu",
        "service": "Tesla Fleet API",
        "kind": kind,
        "name": name,
        "value": value,
        "purpose": purpose,
        "restore": restore,
        "website": AUDIENCE,
        "source": source,
        "status": status,
    }
    try:
        proc = subprocess.run(
            ["python3", CODEX_PASS_SCRIPT, "add"],
            input=json.dumps(record),
            text=True,
            capture_output=True,
            timeout=SUBPROCESS_TIMEOUT_SECONDS,
            check=False,
        )
    except (OSError, subprocess.SubprocessError):
        raise VoltMenuError(f"Failed to record {kind} in CodexPass.")
    if proc.returncode != 0:
        raise VoltMenuError(
            f"CodexPass recording failed for {kind} (exit {proc.returncode})."
        )


def _record_token_response(
    token_data: Dict[str, Any],
    prefix: str,
    purpose: str,
    restore: str,
    source: str,
) -> None:
    access_token = token_data.get("access_token")
    if isinstance(access_token, str) and access_token:
        _record_codex_pass(
            kind="access_token",
            name=f"{prefix}_access_token",
            value=access_token,
            purpose=purpose,
            restore=restore,
            source=source,
        )
    refresh_token = token_data.get("refresh_token")
    if isinstance(refresh_token, str) and refresh_token:
        _record_codex_pass(
            kind="refresh_token",
            name=f"{prefix}_refresh_token",
            value=refresh_token,
            purpose=f"{purpose} refresh",
            restore=restore,
            source=source,
        )


def _load_partner_domain() -> str:
    domain = os.environ.get(PARTNER_DOMAIN_ENV, "").strip().lower()
    label = r"[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?"
    if len(domain) > 253 or not re.fullmatch(rf"(?:{label}\.)+[a-z]{{2,63}}", domain):
        raise VoltMenuError(
            f"Set {PARTNER_DOMAIN_ENV} to your own domain name "
            "(host name only, without https:// or a path)."
        )
    return domain


def cmd_register() -> int:
    partner_domain = _load_partner_domain()
    client_id, client_secret = _load_client_credentials()
    token_data = _post_form_json(
        TOKEN_URL,
        {
            "grant_type": "client_credentials",
            "client_id": client_id,
            "client_secret": client_secret,
            "scope": PARTNER_SCOPE,
            "audience": AUDIENCE,
        },
    )
    access_token = token_data.get("access_token")
    if not isinstance(access_token, str) or not access_token:
        raise VoltMenuError("Partner token response missing access_token.")

    _record_token_response(
        token_data=token_data,
        prefix="partner",
        purpose="Tesla Fleet API partner registration",
        restore="Re-run connect.py register",
        source="VoltMenu connect.py register",
    )

    body = json.dumps({"domain": partner_domain}).encode("utf-8")
    status_code, _ = _http_request_json(
        method="POST",
        url=f"{AUDIENCE}/api/1/partner_accounts",
        headers={
            "Authorization": f"Bearer {access_token}",
            "Content-Type": "application/json",
        },
        body=body,
    )
    print(f"Partner account registration completed (status {status_code}).")
    return 0


class _OAuthCallbackServer(http.server.HTTPServer):
    allow_reuse_address = True

    def __init__(
        self,
        server_address: Tuple[str, int],
        handler_cls: Any,
        expected_state: str,
    ) -> None:
        super().__init__(server_address, handler_cls)
        self.expected_state = expected_state
        self.auth_code: Optional[str] = None
        self.auth_error: Optional[str] = None
        self.done: bool = False


class _OAuthCallbackHandler(http.server.BaseHTTPRequestHandler):
    def log_message(self, format: str, *args: Any) -> None:
        return

    def _send_korean(self, status_code: int, message: str) -> None:
        body = (
            "<!doctype html><html lang=\"ko\"><head><meta charset=\"utf-8\">"
            "<title>VoltMenu 인증</title></head>"
            f"<body><p>{message}</p></body></html>"
        ).encode("utf-8")
        self.send_response(status_code)
        self.send_header("Content-Type", "text/html; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self) -> None:
        server = self.server
        assert isinstance(server, _OAuthCallbackServer)

        host_header = (self.headers.get("Host") or "").strip().lower()
        if host_header != CALLBACK_HOST_HEADER:
            self._send_korean(400, "잘못된 요청 호스트입니다.")
            return

        parsed = urllib.parse.urlsplit(self.path)
        if parsed.path != CALLBACK_PATH:
            self._send_korean(404, "요청한 경로를 찾을 수 없습니다.")
            return

        params = urllib.parse.parse_qs(parsed.query, keep_blank_values=False)
        state_vals = params.get("state")
        received_state = state_vals[0] if state_vals and len(state_vals) == 1 else ""
        if not received_state or not hmac.compare_digest(
            received_state, server.expected_state
        ):
            self._send_korean(400, "인증 상태 확인에 실패했습니다.")
            return

        error_vals = params.get("error")
        if error_vals:
            server.auth_error = "OAuth authorization denied or failed."
            server.done = True
            self._send_korean(400, "인증이 취소되었거나 실패했습니다. 창을 닫아 주세요.")
            return

        code_vals = params.get("code")
        code = code_vals[0] if code_vals and len(code_vals) == 1 else ""
        if not code:
            self._send_korean(400, "인증 코드가 누락되었습니다.")
            return

        server.auth_code = code
        server.done = True
        self._send_korean(200, "인증이 완료되었습니다. 이 창을 닫아도 됩니다.")


def _wait_for_oauth_code(expected_state: str) -> str:
    try:
        server = _OAuthCallbackServer(
            (CALLBACK_BIND_HOST, CALLBACK_PORT),
            _OAuthCallbackHandler,
            expected_state,
        )
    except OSError:
        raise VoltMenuError(
            f"Unable to bind local callback listener on {CALLBACK_BIND_HOST}:{CALLBACK_PORT}."
        )

    server.timeout = 1.0
    deadline = time.monotonic() + LOGIN_WAIT_TIMEOUT_SECONDS
    try:
        while not server.done:
            if time.monotonic() >= deadline:
                raise VoltMenuError("Timed out waiting for OAuth callback.")
            server.handle_request()
    finally:
        server.server_close()

    if server.auth_error:
        raise VoltMenuError(server.auth_error)
    if not server.auth_code:
        raise VoltMenuError("OAuth callback completed without an authorization code.")
    return server.auth_code


def _saved_token_has_scope(scope: str) -> bool:
    """Check the saved access token's scope claim, only to avoid dropping it on re-login."""
    try:
        token = _read_json_file(TOKENS_PATH, "tokens.json").get("access_token")
        if not isinstance(token, str):
            return False
        segment = token.split(".")[1]
        segment += "=" * (-len(segment) % 4)
        claims = json.loads(base64.urlsafe_b64decode(segment))
        scopes = claims.get("scp")
    except (VoltMenuError, IndexError, ValueError, AttributeError):
        return False
    if isinstance(scopes, str):
        scopes = scopes.split()
    return isinstance(scopes, list) and scope in scopes


def cmd_login(with_vehicle_cmds: bool = False) -> int:
    client_id, client_secret = _load_client_credentials()
    scope = USER_SCOPE
    if with_vehicle_cmds or _saved_token_has_scope(COMMAND_SCOPE):
        scope = f"{USER_SCOPE} {COMMAND_SCOPE}"
        print("Requesting vehicle_cmds (vehicle control) consent in addition to read access.")
    state = secrets.token_urlsafe(32)
    params = {
        "response_type": "code",
        "client_id": client_id,
        "redirect_uri": REDIRECT_URI,
        "scope": scope,
        "state": state,
        "locale": LOCALE,
    }
    if scope != USER_SCOPE:
        # Ask again for scopes that an earlier consent did not include.
        params["prompt_missing_scopes"] = "true"
    query = urllib.parse.urlencode(params)
    auth_url = f"{AUTHORIZE_URL}?{query}"
    _write_private_file(AUTHORIZE_URL_PATH, auth_url + "\n")
    print("Authorization URL written to private authorize.url. Waiting for callback.")

    try:
        code = _wait_for_oauth_code(state)
    finally:
        try:
            os.remove(AUTHORIZE_URL_PATH)
        except OSError:
            pass

    token_data = _post_form_json(
        TOKEN_URL,
        {
            "grant_type": "authorization_code",
            "client_id": client_id,
            "client_secret": client_secret,
            "audience": AUDIENCE,
            "code": code,
            "redirect_uri": REDIRECT_URI,
        },
    )
    access_token = token_data.get("access_token")
    if not isinstance(access_token, str) or not access_token:
        raise VoltMenuError("Token exchange response missing access_token.")

    _record_token_response(
        token_data=token_data,
        prefix="user",
        purpose=f"Tesla Fleet API user access ({scope})",
        restore="Re-run connect.py login",
        source="VoltMenu connect.py login",
    )

    stored_tokens: Dict[str, Any] = {
        "access_token": access_token,
        "refresh_token": token_data.get("refresh_token"),
        "token_type": token_data.get("token_type"),
        "expires_in": token_data.get("expires_in"),
        "obtained_at": datetime.datetime.now(datetime.timezone.utc).isoformat(),
    }
    _write_private_file(TOKENS_PATH, json.dumps(stored_tokens, indent=2) + "\n")
    print("Login completed and tokens saved privately.")
    return 0


def _get_bearer_json(url: str, access_token: str) -> Tuple[int, Dict[str, Any]]:
    return _http_request_json(
        method="GET",
        url=url,
        headers={"Authorization": f"Bearer {access_token}"},
    )


def _fetch_vehicle_data(
    vin: str, vehicle_state: Optional[str], access_token: str
) -> Optional[Dict[str, Any]]:
    encoded_vin = urllib.parse.quote(vin, safe="")
    cached_url = f"{AUDIENCE}/api/1/vehicles/{encoded_vin}/vehicle_data_cached"
    try:
        _, payload = _get_bearer_json(cached_url, access_token)
        return payload
    except VoltMenuError as exc:
        msg = str(exc)
        unsupported = any(
            code in msg for code in ("status 404", "status 405", "status 501")
        )
        if not unsupported:
            raise
        if vehicle_state != "online":
            return None

    live_url = (
        f"{AUDIENCE}/api/1/vehicles/{encoded_vin}/vehicle_data?endpoints=charge_state"
    )
    _, payload = _get_bearer_json(live_url, access_token)
    return payload


def cmd_status() -> int:
    tokens = _read_json_file(TOKENS_PATH, "tokens.json")
    access_token = tokens.get("access_token")
    if not isinstance(access_token, str) or not access_token.strip():
        raise VoltMenuError("tokens.json missing valid access_token.")
    access_token = access_token.strip()

    _, vehicles_payload = _get_bearer_json(f"{AUDIENCE}/api/1/vehicles", access_token)
    vehicles = vehicles_payload.get("response")
    if not isinstance(vehicles, list):
        raise VoltMenuError("Unexpected vehicles response format.")

    print(f"vehicles={len(vehicles)}")
    if len(vehicles) != 1:
        return 0

    vehicle = vehicles[0]
    if not isinstance(vehicle, dict):
        raise VoltMenuError("Unexpected vehicle entry format.")

    vin = vehicle.get("vin")
    if not isinstance(vin, str) or not vin.strip():
        raise VoltMenuError("Vehicle entry missing VIN.")
    vehicle_state = vehicle.get("state")
    state_str = vehicle_state if isinstance(vehicle_state, str) else None

    data_payload = _fetch_vehicle_data(vin.strip(), state_str, access_token)
    if data_payload is None:
        print("battery_level=unavailable")
        print("charging_state=unavailable")
        print("timestamp=unavailable")
        return 0

    response_obj = data_payload.get("response")
    charge_state = (
        response_obj.get("charge_state") if isinstance(response_obj, dict) else None
    )
    if not isinstance(charge_state, dict):
        raise VoltMenuError("Vehicle data response missing charge_state.")

    battery_level = charge_state.get("battery_level")
    charging_state = charge_state.get("charging_state")
    timestamp = charge_state.get("timestamp")

    print(f"battery_level={battery_level}")
    print(f"charging_state={charging_state}")
    print(f"timestamp={timestamp}")
    return 0


def _build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="connect.py",
        description="VoltMenu Tesla Fleet API OAuth utility (sends no vehicle commands).",
    )
    subparsers = parser.add_subparsers(dest="command", required=True)
    subparsers.add_parser(
        "register",
        help=f"Register partner account for the domain in {PARTNER_DOMAIN_ENV}.",
    )
    login = subparsers.add_parser("login", help="Run local OAuth login flow.")
    login.add_argument(
        "--with-vehicle-cmds",
        action="store_true",
        help="Also request vehicle_cmds consent, needed for vehicle control.",
    )
    subparsers.add_parser("status", help="Fetch read-only vehicle charge status.")
    return parser


def main(argv: Optional[List[str]] = None) -> int:
    parser = _build_parser()
    args = parser.parse_args(argv)
    try:
        if args.command == "register":
            return cmd_register()
        if args.command == "login":
            return cmd_login(args.with_vehicle_cmds)
        if args.command == "status":
            return cmd_status()
        raise VoltMenuError("Unknown command.")
    except VoltMenuError as exc:
        print(f"Error: {exc}", file=sys.stderr)
        return 1
    except OSError as exc:
        # Do not print the exception itself: it can contain local paths.
        print(f"Error: Local file operation failed (errno {exc.errno}).", file=sys.stderr)
        return 1
    except KeyboardInterrupt:
        print("Interrupted.", file=sys.stderr)
        return 130


if __name__ == "__main__":
    sys.exit(main())
