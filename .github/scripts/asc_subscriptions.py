"""Create the Footfall Pro subscriptions in App Store Connect and report their state.

Reads ASC_KEY_ID, ASC_ISSUER_ID, and ASC_KEY_PATH. Never prints those values.
Safe to re-run: every step looks up what exists before it creates anything.
"""
import os
import sys
import time

import jwt
import requests

API = "https://api.appstoreconnect.apple.com"
BUNDLE = "com.keremsekerci.footfall"
GROUP_NAME = "Footfall Pro"
BASE_TERRITORY = "USA"
LOCALE = "en-US"

PRODUCTS = [
    {
        "productId": "com.keremsekerci.footfall.pro.yearly",
        "name": "Footfall Pro Yearly",
        "period": "ONE_YEAR",
        "price": "39.99",
        "level": 1,
        "trial": "THREE_DAYS",
        "description": "Unlimited mission alarms. Billed yearly.",
        # Territory prices set by hand instead of Apple's equalised price. Nearest price point is used.
        "local": {"TUR": "999.99"},
    },
    {
        "productId": "com.keremsekerci.footfall.pro.monthly",
        "name": "Footfall Pro Monthly",
        "period": "ONE_MONTH",
        "price": "9.99",
        "level": 1,
        "trial": None,
        "description": "Unlimited mission alarms. Billed monthly.",
        "local": {"TUR": "199.99"},
    },
]

_token = {"value": None, "exp": 0}


def token():
    now = int(time.time())
    if _token["value"] and _token["exp"] - now > 60:
        return _token["value"]
    key = open(os.environ["ASC_KEY_PATH"]).read()
    _token["exp"] = now + 600
    _token["value"] = jwt.encode(
        {"iss": os.environ["ASC_ISSUER_ID"], "iat": now, "exp": _token["exp"], "aud": "appstoreconnect-v1"},
        key,
        algorithm="ES256",
        headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"},
    )
    return _token["value"]


def call(method, path, body=None, retries=4):
    url = path if path.startswith("http") else API + path
    for attempt in range(retries):
        headers = {"Authorization": "Bearer " + token()}
        if body is not None:
            headers["Content-Type"] = "application/json"
        response = requests.request(method, url, headers=headers, json=body, timeout=60)
        if response.status_code in (429, 500, 502, 503) and attempt < retries - 1:
            time.sleep(2 * (attempt + 1))
            continue
        payload = {}
        if response.content:
            try:
                payload = response.json()
            except ValueError:
                payload = {"raw": "non-json body omitted"}
        return response.status_code, payload
    return 0, {}


def errors(payload):
    lines = []
    for item in payload.get("errors") or []:
        lines.append(f"{item.get('code') or ''} {item.get('title') or ''} {item.get('detail') or ''}".strip())
    return lines or ["no error detail"]


def report(label, status, payload, ok=(200, 201)):
    print(f"{label} HTTP {status}")
    if status not in ok:
        for line in errors(payload):
            print(f"  error: {line}")
    return status in ok


def pages(path):
    """Yield every item of a paginated GET."""
    url = path
    while url:
        status, payload = call("GET", url)
        if status != 200:
            report("list " + path.split("?")[0], status, payload)
            return
        for item in payload.get("data") or []:
            yield item, payload
        url = (payload.get("links") or {}).get("next")


def find_app():
    status, payload = call("GET", f"/v1/apps?filter[bundleId]={BUNDLE}&limit=5")
    if not report("app lookup", status, payload) or not payload.get("data"):
        return None
    app = payload["data"][0]
    print(f"app id={app['id']} name={app['attributes'].get('name')}")
    return app["id"]


def ensure_group(app_id):
    status, payload = call("GET", f"/v1/apps/{app_id}/subscriptionGroups?limit=50")
    if not report("group list", status, payload):
        return None
    groups = payload.get("data") or []
    for group in groups:
        if group["attributes"].get("referenceName") == GROUP_NAME:
            print(f"group exists id={group['id']} name={GROUP_NAME}")
            return group["id"]
    if groups:
        group = groups[0]
        print(f"group exists id={group['id']} name={group['attributes'].get('referenceName')}")
        return group["id"]
    status, payload = call(
        "POST",
        "/v1/subscriptionGroups",
        {
            "data": {
                "type": "subscriptionGroups",
                "attributes": {"referenceName": GROUP_NAME},
                "relationships": {"app": {"data": {"type": "apps", "id": app_id}}},
            }
        },
    )
    if not report("group create", status, payload):
        return None
    print(f"group created id={payload['data']['id']}")
    return payload["data"]["id"]


def ensure_group_localization(group_id):
    status, payload = call("GET", f"/v1/subscriptionGroups/{group_id}/subscriptionGroupLocalizations?limit=50")
    if not report("group localizations list", status, payload):
        return
    for item in payload.get("data") or []:
        if item["attributes"].get("locale") == LOCALE:
            print(f"group localization exists id={item['id']}")
            return
    status, payload = call(
        "POST",
        "/v1/subscriptionGroupLocalizations",
        {
            "data": {
                "type": "subscriptionGroupLocalizations",
                "attributes": {"locale": LOCALE, "name": GROUP_NAME, "customAppName": "Footfall Alarm"},
                "relationships": {
                    "subscriptionGroup": {"data": {"type": "subscriptionGroups", "id": group_id}}
                },
            }
        },
    )
    if report("group localization create", status, payload):
        print(f"group localization created id={payload['data']['id']}")


def ensure_subscription(group_id, product):
    status, payload = call("GET", f"/v1/subscriptionGroups/{group_id}/subscriptions?limit=50")
    if not report("subscriptions list", status, payload):
        return None
    for item in payload.get("data") or []:
        if item["attributes"].get("productId") == product["productId"]:
            print(f"subscription exists product={product['productId']} id={item['id']}")
            return item["id"]
    status, payload = call(
        "POST",
        "/v1/subscriptions",
        {
            "data": {
                "type": "subscriptions",
                "attributes": {
                    "name": product["name"],
                    "productId": product["productId"],
                    "subscriptionPeriod": product["period"],
                    "groupLevel": product["level"],
                    "familySharable": False,
                },
                "relationships": {"group": {"data": {"type": "subscriptionGroups", "id": group_id}}},
            }
        },
    )
    if not report(f"subscription create {product['productId']}", status, payload):
        return None
    print(f"subscription created product={product['productId']} id={payload['data']['id']}")
    return payload["data"]["id"]


def ensure_localization(sub_id, product):
    status, payload = call("GET", f"/v1/subscriptions/{sub_id}/subscriptionLocalizations?limit=50")
    if not report("localizations list", status, payload):
        return
    for item in payload.get("data") or []:
        if item["attributes"].get("locale") == LOCALE:
            print(f"localization exists product={product['productId']} id={item['id']}")
            return
    status, payload = call(
        "POST",
        "/v1/subscriptionLocalizations",
        {
            "data": {
                "type": "subscriptionLocalizations",
                "attributes": {"locale": LOCALE, "name": product["name"], "description": product["description"]},
                "relationships": {"subscription": {"data": {"type": "subscriptions", "id": sub_id}}},
            }
        },
    )
    if report(f"localization create {product['productId']}", status, payload):
        print(f"localization created product={product['productId']} id={payload['data']['id']}")


def territory_of(price_point):
    return (((price_point.get("relationships") or {}).get("territory") or {}).get("data") or {}).get("id")


def find_base_price_point(sub_id, price):
    path = f"/v1/subscriptions/{sub_id}/pricePoints?filter[territory]={BASE_TERRITORY}&include=territory&limit=200"
    for item, _ in pages(path):
        if item["attributes"].get("customerPrice") == price:
            return item["id"]
    return None


def equalized_price_points(base_point_id):
    points = []
    for item, _ in pages(f"/v1/subscriptionPricePoints/{base_point_id}/equalizations?include=territory&limit=200"):
        territory = territory_of(item)
        if territory:
            points.append((territory, item["id"], item["attributes"].get("customerPrice")))
    return points


def existing_price_territories(sub_id):
    have = set()
    for item, _ in pages(f"/v1/subscriptions/{sub_id}/prices?include=territory&limit=200"):
        territory = ((item.get("relationships") or {}).get("territory") or {}).get("data") or {}
        if territory.get("id"):
            have.add(territory["id"])
    return have


def create_price(sub_id, territory, point_id):
    status, payload = call(
        "POST",
        "/v1/subscriptionPrices",
        {
            "data": {
                "type": "subscriptionPrices",
                "attributes": {"preserveCurrentPrice": False},
                "relationships": {
                    "subscription": {"data": {"type": "subscriptions", "id": sub_id}},
                    "subscriptionPricePoint": {"data": {"type": "subscriptionPricePoints", "id": point_id}},
                    "territory": {"data": {"type": "territories", "id": territory}},
                },
            }
        },
    )
    return status, payload


def ensure_prices(sub_id, product):
    have = existing_price_territories(sub_id)
    print(f"prices already set for {len(have)} territories product={product['productId']}")
    base = find_base_price_point(sub_id, product["price"])
    if base is None:
        print(f"price error: no {BASE_TERRITORY} price point with customerPrice {product['price']}")
        return
    plan = [(BASE_TERRITORY, base, product["price"])] + equalized_price_points(base)
    created = failed = 0
    seen = set()
    for territory, point_id, customer_price in plan:
        if territory in seen or territory in have:
            continue
        seen.add(territory)
        status, payload = create_price(sub_id, territory, point_id)
        if status == 201:
            created += 1
        else:
            failed += 1
            print(f"price create {territory} HTTP {status}")
            for line in errors(payload)[:2]:
                print(f"  error: {line}")
    print(f"prices product={product['productId']} created={created} failed={failed} planned={len(plan)}")


def current_price_point(sub_id, territory):
    path = f"/v1/subscriptions/{sub_id}/prices?filter[territory]={territory}&include=subscriptionPricePoint&limit=50"
    latest = None
    for item, _ in pages(path):
        start = (item.get("attributes") or {}).get("startDate") or ""
        point = (((item.get("relationships") or {}).get("subscriptionPricePoint") or {}).get("data") or {}).get("id")
        if point and (latest is None or start >= latest[0]):
            latest = (start, point)
    return latest[1] if latest else None


def nearest_price_point(sub_id, territory, target):
    want = float(target)
    best = None
    for item, _ in pages(f"/v1/subscriptions/{sub_id}/pricePoints?filter[territory]={territory}&limit=200"):
        try:
            price = float(item["attributes"].get("customerPrice"))
        except (TypeError, ValueError):
            continue
        gap = abs(price - want)
        if best is None or gap < best[0]:
            best = (gap, item["id"], price)
    return best


def ensure_local_prices(sub_id, product):
    for territory, target in (product.get("local") or {}).items():
        found = nearest_price_point(sub_id, territory, target)
        if found is None:
            print(f"local price {territory}: no price points")
            continue
        _, point_id, price = found
        if current_price_point(sub_id, territory) == point_id:
            print(f"local price {territory} already {price}")
            continue
        status, payload = create_price(sub_id, territory, point_id)
        print(f"local price {territory} -> {price} HTTP {status}")
        if status != 201:
            for line in errors(payload)[:2]:
                print(f"  error: {line}")


def all_territories():
    return [item["id"] for item, _ in pages("/v1/territories?limit=200")]


def ensure_trial(sub_id, product):
    if not product["trial"]:
        return
    have = list(pages(f"/v1/subscriptions/{sub_id}/introductoryOffers?limit=200"))
    if have:
        print(f"introductory offers exist product={product['productId']} count={len(have)}")
        return
    status, payload = call(
        "POST",
        "/v1/subscriptionIntroductoryOffers",
        {
            "data": {
                "type": "subscriptionIntroductoryOffers",
                "attributes": {"duration": product["trial"], "offerMode": "FREE_TRIAL", "numberOfPeriods": 1},
                "relationships": {"subscription": {"data": {"type": "subscriptions", "id": sub_id}}},
            }
        },
    )
    if report(f"trial create (all territories) {product['productId']}", status, payload):
        print(f"trial created id={payload['data']['id']}")
        return
    print("falling back to one trial offer per territory")
    created = failed = 0
    for territory in all_territories():
        status, payload = call(
            "POST",
            "/v1/subscriptionIntroductoryOffers",
            {
                "data": {
                    "type": "subscriptionIntroductoryOffers",
                    "attributes": {"duration": product["trial"], "offerMode": "FREE_TRIAL", "numberOfPeriods": 1},
                    "relationships": {
                        "subscription": {"data": {"type": "subscriptions", "id": sub_id}},
                        "territory": {"data": {"type": "territories", "id": territory}},
                    },
                }
            },
        )
        if status == 201:
            created += 1
        else:
            failed += 1
            if failed <= 3:
                print(f"trial create {territory} HTTP {status}")
                for line in errors(payload)[:2]:
                    print(f"  error: {line}")
    print(f"trials product={product['productId']} created={created} failed={failed}")


def ensure_availability(sub_id, product):
    status, payload = call("GET", f"/v1/subscriptions/{sub_id}/subscriptionAvailability")
    if status == 200 and payload.get("data"):
        print(f"availability exists product={product['productId']} id={payload['data']['id']}")
        return
    territories = all_territories()
    status, payload = call(
        "POST",
        "/v1/subscriptionAvailabilities",
        {
            "data": {
                "type": "subscriptionAvailabilities",
                "attributes": {"availableInNewTerritories": True},
                "relationships": {
                    "subscription": {"data": {"type": "subscriptions", "id": sub_id}},
                    "availableTerritories": {
                        "data": [{"type": "territories", "id": t} for t in territories]
                    },
                },
            }
        },
    )
    if report(f"availability create {product['productId']}", status, payload):
        print(f"availability created territories={len(territories)}")


def summarize(sub_id, product):
    status, payload = call("GET", f"/v1/subscriptions/{sub_id}")
    if status == 200:
        attrs = payload["data"]["attributes"]
        print(
            f"SUMMARY product={attrs.get('productId')} id={sub_id} name={attrs.get('name')!r} "
            f"period={attrs.get('subscriptionPeriod')} state={attrs.get('state')} "
            f"groupLevel={attrs.get('groupLevel')} reviewNote={'set' if attrs.get('reviewNote') else 'empty'}"
        )
    else:
        report("summary", status, payload)
    prices = list(pages(f"/v1/subscriptions/{sub_id}/prices?include=subscriptionPricePoint,territory&limit=200"))
    print(f"SUMMARY prices territories={len(prices)}")
    status, payload = call(
        "GET", f"/v1/subscriptions/{sub_id}/prices?filter[territory]={BASE_TERRITORY}&include=subscriptionPricePoint"
    )
    for inc in (payload.get("included") or []):
        if inc.get("type") == "subscriptionPricePoints":
            print(f"SUMMARY {BASE_TERRITORY} customerPrice={inc['attributes'].get('customerPrice')} proceeds={inc['attributes'].get('proceeds')}")
    offers = list(pages(f"/v1/subscriptions/{sub_id}/introductoryOffers?limit=200"))
    modes = sorted({f"{o['attributes'].get('offerMode')}/{o['attributes'].get('duration')}" for o, _ in offers})
    print(f"SUMMARY introductory offers={len(offers)} kinds={modes}")
    locs = list(pages(f"/v1/subscriptions/{sub_id}/subscriptionLocalizations?limit=50"))
    print(f"SUMMARY localizations={[(l['attributes'].get('locale'), l['attributes'].get('state')) for l, _ in locs]}")
    status, payload = call("GET", f"/v1/subscriptions/{sub_id}/images?limit=5")
    print(f"SUMMARY promotional images HTTP {status} count={len(payload.get('data') or [])}")
    status, payload = call("GET", f"/v1/subscriptions/{sub_id}/appStoreReviewScreenshot")
    shot = payload.get("data") if status == 200 else None
    print(f"SUMMARY review screenshot HTTP {status} present={bool(shot)}")


def main():
    missing = [n for n in ("ASC_KEY_ID", "ASC_ISSUER_ID", "ASC_KEY_PATH") if not os.environ.get(n)]
    if missing:
        print("missing " + ", ".join(missing))
        return 1
    app_id = find_app()
    if app_id is None:
        print("no app record; nothing to do")
        return 1
    group_id = ensure_group(app_id)
    if group_id is None:
        return 1
    ensure_group_localization(group_id)
    ids = []
    for product in PRODUCTS:
        print(f"--- {product['productId']}")
        sub_id = ensure_subscription(group_id, product)
        if sub_id is None:
            continue
        ids.append((sub_id, product))
        ensure_localization(sub_id, product)
        ensure_availability(sub_id, product)
        ensure_prices(sub_id, product)
        ensure_local_prices(sub_id, product)
        ensure_trial(sub_id, product)
    print("=== final state")
    for sub_id, product in ids:
        summarize(sub_id, product)
    return 0


if __name__ == "__main__":
    sys.exit(main())
