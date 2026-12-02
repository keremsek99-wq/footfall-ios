"""Register com.keremsekerci.footfall and report whether an App Store Connect app can be created.

Reads ASC_KEY_ID, ASC_ISSUER_ID, and ASC_KEY_PATH. Never prints those values.
"""
import json
import os
import sys
import time

import jwt
import requests

API = "https://api.appstoreconnect.apple.com"
BUNDLE = "com.keremsekerci.footfall"
YEARLY = "com.keremsekerci.footfall.pro.yearly"
MONTHLY = "com.keremsekerci.footfall.pro.monthly"
NAMES = ["Footfall", "Footfall Alarm"]


def token():
    key = open(os.environ["ASC_KEY_PATH"]).read()
    now = int(time.time())
    return jwt.encode(
        {
            "iss": os.environ["ASC_ISSUER_ID"],
            "iat": now,
            "exp": now + 600,
            "aud": "appstoreconnect-v1",
        },
        key,
        algorithm="ES256",
        headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"},
    )


def call(method, path, body=None):
    headers = {"Authorization": "Bearer " + token()}
    if body is not None:
        headers["Content-Type"] = "application/json"
    response = requests.request(method, API + path, headers=headers, json=body, timeout=60)
    payload = {}
    if response.content:
        try:
            payload = response.json()
        except ValueError:
            payload = {"raw": "non-json body omitted"}
    return response.status_code, payload


def errors(payload):
    lines = []
    for item in payload.get("errors") or []:
        code = item.get("code") or ""
        title = item.get("title") or ""
        detail = item.get("detail") or ""
        lines.append(f"{code} {title} {detail}".strip())
    return lines or ["no error detail"]


def ensure_bundle():
    status, payload = call("GET", f"/v1/bundleIds?filter[identifier]={BUNDLE}&limit=5")
    print(f"bundle lookup HTTP {status}")
    if status != 200:
        for line in errors(payload):
            print(f"bundle lookup error: {line}")
        return None
    found = payload.get("data") or []
    if found:
        print(f"bundle already registered id={found[0]['id']}")
        return found[0]["id"]
    status, payload = call(
        "POST",
        "/v1/bundleIds",
        {
            "data": {
                "type": "bundleIds",
                "attributes": {
                    "identifier": BUNDLE,
                    "name": "Footfall",
                    "platform": "IOS",
                },
            }
        },
    )
    print(f"bundle create HTTP {status}")
    if status == 201:
        print(f"bundle created id={payload['data']['id']}")
        return payload["data"]["id"]
    for line in errors(payload):
        print(f"bundle create error: {line}")
    return None


def find_app():
    status, payload = call("GET", f"/v1/apps?filter[bundleId]={BUNDLE}&limit=5")
    print(f"app lookup HTTP {status}")
    if status != 200:
        for line in errors(payload):
            print(f"app lookup error: {line}")
        return None
    found = payload.get("data") or []
    if not found:
        print("app record missing")
        return None
    app = found[0]
    name = (app.get("attributes") or {}).get("name")
    print(f"app already exists id={app['id']} name={name}")
    return app["id"]


def create_app(bundle_resource_id):
    for name in NAMES:
        attributes = {
            "bundleId": BUNDLE,
            "name": name,
            "primaryLocale": "en-US",
            "sku": BUNDLE,
        }
        body = {"data": {"type": "apps", "attributes": attributes}}
        status, payload = call("POST", "/v1/apps", body)
        print(f"app create name={name!r} HTTP {status}")
        if status == 201:
            app = payload["data"]
            used = (app.get("attributes") or {}).get("name") or name
            print(f"app created id={app['id']} name={used}")
            return app["id"]
        for line in errors(payload):
            print(f"app create error: {line}")
        if bundle_resource_id and status in (400, 409, 422):
            related = {
                "data": {
                    "type": "apps",
                    "attributes": {
                        "name": name,
                        "primaryLocale": "en-US",
                        "sku": BUNDLE,
                    },
                    "relationships": {
                        "bundleId": {
                            "data": {"type": "bundleIds", "id": bundle_resource_id}
                        }
                    },
                }
            }
            status, payload = call("POST", "/v1/apps", related)
            print(f"app create relationship name={name!r} HTTP {status}")
            if status == 201:
                app = payload["data"]
                used = (app.get("attributes") or {}).get("name") or name
                print(f"app created id={app['id']} name={used}")
                return app["id"]
            for line in errors(payload):
                print(f"app create error: {line}")
        if status == 403:
            print("app create refused. The public API does not create the app record.")
            return None
    return None


def ensure_subscriptions(app_id):
    status, payload = call("GET", f"/v1/apps/{app_id}/subscriptionGroups?limit=20")
    print(f"subscription groups HTTP {status}")
    if status != 200:
        for line in errors(payload):
            print(f"subscription groups error: {line}")
        print("subscriptions pending: could not read groups")
        return
    group_id = None
    for group in payload.get("data") or []:
        group_id = group["id"]
        break
    if group_id is None:
        status, payload = call(
            "POST",
            "/v1/subscriptionGroups",
            {
                "data": {
                    "type": "subscriptionGroups",
                    "attributes": {"referenceName": "Footfall Pro"},
                    "relationships": {
                        "app": {"data": {"type": "apps", "id": app_id}}
                    },
                }
            },
        )
        print(f"subscription group create HTTP {status}")
        if status != 201:
            for line in errors(payload):
                print(f"subscription group error: {line}")
            print("subscriptions pending: group was not created")
            return
        group_id = payload["data"]["id"]
    status, payload = call("GET", f"/v1/subscriptionGroups/{group_id}/subscriptions?limit=50")
    print(f"subscriptions list HTTP {status}")
    if status != 200:
        for line in errors(payload):
            print(f"subscriptions list error: {line}")
        print("subscriptions pending: could not list products")
        return
    have = {
        (item.get("attributes") or {}).get("productId")
        for item in payload.get("data") or []
    }
    for product, period, label in (
        (YEARLY, "ONE_YEAR", "Yearly"),
        (MONTHLY, "ONE_MONTH", "Monthly"),
    ):
        if product in have:
            print(f"subscription already exists product={product}")
            continue
        status, payload = call(
            "POST",
            "/v1/subscriptions",
            {
                "data": {
                    "type": "subscriptions",
                    "attributes": {
                        "name": label,
                        "productId": product,
                        "subscriptionPeriod": period,
                    },
                    "relationships": {
                        "group": {
                            "data": {"type": "subscriptionGroups", "id": group_id}
                        }
                    },
                }
            },
        )
        print(f"subscription create product={product} HTTP {status}")
        if status != 201:
            for line in errors(payload):
                print(f"subscription create error: {line}")


def main():
    missing = [name for name in ("ASC_KEY_ID", "ASC_ISSUER_ID", "ASC_KEY_PATH") if not os.environ.get(name)]
    if missing:
        print("missing " + ", ".join(missing))
        return 1
    bundle_id = ensure_bundle()
    app_id = find_app()
    if app_id is None and bundle_id is not None:
        app_id = create_app(bundle_id)
    if app_id is None:
        print("subscriptions pending: no app record")
        print("manual: App Store Connect → Apps → + → New App, iOS, name Footfall (or Footfall Alarm if that name is taken), bundle com.keremsekerci.footfall, SKU com.keremsekerci.footfall, primary language English (U.S.).")
        return 0
    ensure_subscriptions(app_id)
    return 0


if __name__ == "__main__":
    sys.exit(main())
