"""Create the Footfall Pro subscriptions and the lifetime purchase in App Store Connect,
bring their prices, trial and localizations to the values below, and report their state.

Reads ASC_KEY_ID, ASC_ISSUER_ID, and ASC_KEY_PATH. Never prints those values.
Safe to re-run: every step looks up what exists before it creates or changes anything.

Prices (approved 09.12.2026, product spec Faz 1): yearly $29.99 with a 7-day free trial,
monthly $4.99, lifetime $59.99. Other territories take Apple's equalised price, except
the hand-set Turkish prices in "local".
"""
import datetime
import hashlib
import os
import sys
import time
from pathlib import Path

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
        "price": "29.99",
        "level": 1,
        "trial": "ONE_WEEK",
        "description": "Unlimited mission alarms. Billed yearly.",
        # Territory prices set by hand instead of Apple's equalised price. Nearest price point is used.
        # Turkey keeps the earlier ratio to the US price (999.99 TRY for $39.99).
        "local": {"TUR": "749.99"},
        "localizations": {
            "en-US": ("Yorgan Pro Yearly", "Unlimited mission alarms. Billed yearly."),
            "tr": ("Yorgan Pro Yıllık", "Sınırsız görevli alarm. Yıllık ödenir."),
            "de-DE": ("Yorgan Pro Jährlich", "Unbegrenzte Wecker mit Aufgabe. Jährlich."),
            "fr-FR": ("Yorgan Pro Annuel", "Alarmes à mission illimitées. Annuel."),
            "es-ES": ("Yorgan Pro Anual", "Alarmas con misión ilimitadas. Anual."),
            "es-MX": ("Yorgan Pro Anual", "Alarmas con misión ilimitadas. Anual."),
            "ja": ("Yorgan Pro 年額", "ミッション付きアラームが無制限。年額払い。"),
        },
    },
    {
        "productId": "com.keremsekerci.footfall.pro.monthly",
        "name": "Footfall Pro Monthly",
        "period": "ONE_MONTH",
        "price": "4.99",
        "level": 1,
        "trial": None,
        "description": "Unlimited mission alarms. Billed monthly.",
        "local": {"TUR": "99.99"},
        "localizations": {
            "en-US": ("Yorgan Pro Monthly", "Unlimited mission alarms. Billed monthly."),
            "tr": ("Yorgan Pro Aylık", "Sınırsız görevli alarm. Aylık ödenir."),
            "de-DE": ("Yorgan Pro Monatlich", "Unbegrenzte Wecker mit Aufgabe. Monatlich."),
            "fr-FR": ("Yorgan Pro Mensuel", "Alarmes à mission illimitées. Mensuel."),
            "es-ES": ("Yorgan Pro Mensual", "Alarmas con misión ilimitadas. Mensual."),
            "es-MX": ("Yorgan Pro Mensual", "Alarmas con misión ilimitadas. Mensual."),
            "ja": ("Yorgan Pro 月額", "ミッション付きアラームが無制限。月額払い。"),
        },
    },
]

LIFETIME = {
    "productId": "com.keremsekerci.footfall.pro.lifetime",
    "name": "Footfall Pro Lifetime",
    "price": "59.99",
    "local": {"TUR": "1499.99"},
    "localizations": {
        "en-US": ("Yorgan Pro Lifetime", "Every Pro feature, paid once."),
        "tr": ("Yorgan Pro Ömür Boyu", "Tüm Pro özellikler, tek ödeme."),
        "de-DE": ("Yorgan Pro Lebenslang", "Alle Pro-Funktionen, einmal bezahlt."),
        "fr-FR": ("Yorgan Pro à vie", "Toutes les fonctions Pro, payées une fois."),
        "es-ES": ("Yorgan Pro de por vida", "Todo Pro con un solo pago."),
        "es-MX": ("Yorgan Pro de por vida", "Todo Pro con un solo pago."),
        "ja": ("Yorgan Pro 買い切り", "すべてのPro機能を一度の支払いで。"),
    },
}

# What App Review needs to find and test the purchases. Set on every product.
REVIEW_NOTE = (
    "The plans are on the Yorgan paywall. It appears right after onboarding (hold the button on the "
    "last step), and later from Settings > Yorgan Pro, from Add alarm when one alarm already exists, "
    "and from the Insights card on Home. Yearly, monthly and lifetime are listed there; Restore Purchases "
    "is under the plans. One alarm works without a purchase."
)

# Paywall image for the review screenshot: REVIEW_SHOT, set by the workflow to
# Brand/app-store/review/purchase-review.png (the Footfall Pro sheet with all three plans,
# English, footer cropped). Missing file: the step is skipped.
REVIEW_SHOT = os.environ.get("REVIEW_SHOT", "")

GROUP_LOCALIZATIONS = {
    locale: ("Yorgan Pro", "Yorgan")
    for locale in ("en-US", "tr", "de-DE", "fr-FR", "es-ES", "es-MX", "ja")
}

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
    have = {item["attributes"].get("locale"): item for item in payload.get("data") or []}
    for locale, (name, app_name) in GROUP_LOCALIZATIONS.items():
        item = have.get(locale)
        if item:
            attrs = item["attributes"]
            if attrs.get("name") == name and attrs.get("customAppName") == app_name:
                print(f"group localization current locale={locale}")
                continue
            status, payload = call("PATCH", f"/v1/subscriptionGroupLocalizations/{item['id']}", {
                "data": {"type": "subscriptionGroupLocalizations", "id": item["id"],
                         "attributes": {"name": name, "customAppName": app_name}}})
            report(f"group localization update {locale}", status, payload)
            continue
        status, payload = call(
            "POST",
            "/v1/subscriptionGroupLocalizations",
            {
                "data": {
                    "type": "subscriptionGroupLocalizations",
                    "attributes": {"locale": locale, "name": name, "customAppName": app_name},
                    "relationships": {
                        "subscriptionGroup": {"data": {"type": "subscriptionGroups", "id": group_id}}
                    },
                }
            },
        )
        if report(f"group localization create {locale}", status, payload):
            print(f"group localization created locale={locale} id={payload['data']['id']}")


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
    existing = {item["attributes"].get("locale"): item for item in payload.get("data") or []}
    for locale, (name, description) in product["localizations"].items():
        item = existing.get(locale)
        if item:
            attrs = item["attributes"]
            if attrs.get("name") == name and attrs.get("description") == description:
                print(f"localization current product={product['productId']} locale={locale}")
                continue
            status, payload = call(
                "PATCH",
                f"/v1/subscriptionLocalizations/{item['id']}",
                {"data": {"type": "subscriptionLocalizations", "id": item["id"],
                          "attributes": {"name": name, "description": description}}},
            )
            report(f"localization update {product['productId']} {locale}", status, payload)
            continue
        status, payload = call(
            "POST",
            "/v1/subscriptionLocalizations",
            {
                "data": {
                    "type": "subscriptionLocalizations",
                    "attributes": {"locale": locale, "name": name, "description": description},
                    "relationships": {"subscription": {"data": {"type": "subscriptions", "id": sub_id}}},
                }
            },
        )
        if report(f"localization create {product['productId']} {locale}", status, payload):
            print(f"localization created product={product['productId']} locale={locale}")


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


def existing_price_points(sub_id):
    """Territory -> every price point id it has a price entry for (current or scheduled)."""
    have = {}
    for item, _ in pages(f"/v1/subscriptions/{sub_id}/prices?include=territory,subscriptionPricePoint&limit=200"):
        rel = item.get("relationships") or {}
        territory = ((rel.get("territory") or {}).get("data") or {}).get("id")
        point = ((rel.get("subscriptionPricePoint") or {}).get("data") or {}).get("id")
        if territory and point:
            have.setdefault(territory, set()).add(point)
    return have


def tomorrow():
    return (datetime.datetime.utcnow().date() + datetime.timedelta(days=1)).isoformat()


def create_price(sub_id, territory, point_id, start=None):
    attributes = {"preserveCurrentPrice": False}
    if start:
        attributes["startDate"] = start
    status, payload = call(
        "POST",
        "/v1/subscriptionPrices",
        {
            "data": {
                "type": "subscriptionPrices",
                "attributes": attributes,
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
    """Every territory gets the planned price point. A territory that already has another
    price gets a new one: immediately where App Store Connect allows it, otherwise from tomorrow."""
    have = existing_price_points(sub_id)
    print(f"prices exist for {len(have)} territories product={product['productId']}")
    base = find_base_price_point(sub_id, product["price"])
    if base is None:
        print(f"price error: no {BASE_TERRITORY} price point with customerPrice {product['price']}")
        return
    plan = [(BASE_TERRITORY, base, product["price"])] + equalized_price_points(base)
    local = set((product.get("local") or {}).keys())
    created = scheduled = current = failed = 0
    seen = set()
    for territory, point_id, customer_price in plan:
        if territory in seen or territory in local:
            continue
        seen.add(territory)
        if point_id in have.get(territory, set()):
            current += 1
            continue
        status, payload = create_price(sub_id, territory, point_id)
        if status != 201 and territory in have:
            status, payload = create_price(sub_id, territory, point_id, start=tomorrow())
            if status == 201:
                scheduled += 1
                continue
        if status == 201:
            created += 1
        else:
            failed += 1
            if failed <= 5:
                print(f"price create {territory} HTTP {status}")
                for line in errors(payload)[:2]:
                    print(f"  error: {line}")
    print(f"prices product={product['productId']} current={current} created={created} "
          f"scheduled={scheduled} failed={failed} planned={len(plan)}")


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
        if status != 201:
            status, payload = create_price(sub_id, territory, point_id, start=tomorrow())
        print(f"local price {territory} -> {price} HTTP {status}")
        if status != 201:
            for line in errors(payload)[:2]:
                print(f"  error: {line}")


def all_territories():
    return [item["id"] for item, _ in pages("/v1/territories?limit=200")]


def ensure_trial(sub_id, product):
    offers = [item for item, _ in pages(f"/v1/subscriptions/{sub_id}/introductoryOffers?limit=200")]
    wanted = product["trial"]
    stale = [o for o in offers
             if not wanted or o["attributes"].get("duration") != wanted or o["attributes"].get("offerMode") != "FREE_TRIAL"]
    removed = kept_failed = 0
    for offer in stale:
        status, payload = call("DELETE", f"/v1/subscriptionIntroductoryOffers/{offer['id']}")
        if status in (200, 204):
            removed += 1
        else:
            kept_failed += 1
            if kept_failed <= 3:
                report(f"trial delete {offer['id']}", status, payload, ok=(200, 204))
    if stale:
        print(f"old introductory offers product={product['productId']} removed={removed} failed={kept_failed}")
    if not wanted:
        return
    if len(offers) - len(stale) > 0:
        print(f"introductory offers current product={product['productId']} count={len(offers) - len(stale)}")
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
    delivery = ((shot or {}).get("attributes") or {}).get("assetDeliveryState") or {}
    print(f"SUMMARY review screenshot HTTP {status} present={bool(shot)} delivery={delivery.get('state')}")


# --- Review contact ----------------------------------------------------------------------------

def review_phone(own_app_id=None):
    """The App Review contact phone: the REVIEW_PHONE secret, or else the phone already on file
    in this account (another app's App Store or beta review details). Never printed."""
    phone = os.environ.get("REVIEW_PHONE", "").strip()
    if phone:
        print("review phone: from REVIEW_PHONE")
        return phone
    for app, _ in pages("/v1/apps?limit=200"):
        if app["id"] == own_app_id:
            continue
        name = app["attributes"].get("name")
        for version, _ in pages(f"/v1/apps/{app['id']}/appStoreVersions?limit=10"):
            status, payload = call("GET", f"/v1/appStoreVersions/{version['id']}/appStoreReviewDetail")
            found = (((payload.get("data") or {}).get("attributes") or {}).get("contactPhone") or "").strip() \
                if status == 200 else ""
            if found:
                print(f"review phone: from the App Store review details of {name}")
                return found
        status, payload = call("GET", f"/v1/apps/{app['id']}/betaAppReviewDetail")
        found = (((payload.get("data") or {}).get("attributes") or {}).get("contactPhone") or "").strip() \
            if status == 200 else ""
        if found:
            print(f"review phone: from the beta review details of {name}")
            return found
    print("review phone: none in REVIEW_PHONE or in this account")
    return ""


# --- Review note and review screenshot ---------------------------------------------------------

def upload_review_shot(kind, owner_rel, owner_type, owner_id, existing_path):
    """kind: subscriptionAppStoreReviewScreenshots or inAppPurchaseAppStoreReviewScreenshots."""
    path = Path(REVIEW_SHOT) if REVIEW_SHOT else None
    if not path or not path.is_file():
        print(f"review screenshot skipped for {owner_id}: no REVIEW_SHOT file")
        return
    data = path.read_bytes()
    checksum = hashlib.md5(data).hexdigest()
    status, payload = call("GET", existing_path)
    current = (payload.get("data") or None) if status == 200 else None
    if current:
        delivered = (current["attributes"].get("assetDeliveryState") or {}).get("state") == "COMPLETE"
        if current["attributes"].get("sourceFileChecksum") == checksum and delivered:
            print(f"review screenshot current for {owner_id}")
            return
        status, payload = call("DELETE", f"/v1/{kind}/{current['id']}")
        report(f"review screenshot remove {owner_id}", status, payload, ok=(200, 204))
    status, payload = call("POST", f"/v1/{kind}", {
        "data": {
            "type": kind,
            "attributes": {"fileName": "paywall.png", "fileSize": len(data)},
            "relationships": {owner_rel: {"data": {"type": owner_type, "id": owner_id}}},
        }
    })
    if not report(f"review screenshot reserve {owner_id}", status, payload):
        return
    shot = payload["data"]
    for op in shot["attributes"].get("uploadOperations") or []:
        chunk = data[op["offset"]: op["offset"] + op["length"]]
        headers = {h["name"]: h["value"] for h in op.get("requestHeaders") or []}
        response = requests.request(op["method"], op["url"], headers=headers, data=chunk, timeout=120)
        if response.status_code >= 300:
            print(f"  review screenshot upload part HTTP {response.status_code}")
    status, payload = call("PATCH", f"/v1/{kind}/{shot['id']}", {
        "data": {"type": kind, "id": shot["id"], "attributes": {"uploaded": True, "sourceFileChecksum": checksum}}
    })
    if not report(f"review screenshot commit {owner_id}", status, payload):
        return
    # Apple checks the image after the upload; a wrong size only shows up here.
    for _ in range(24):
        time.sleep(5)
        status, payload = call("GET", f"/v1/{kind}/{shot['id']}")
        delivery = (payload.get("data") or {}).get("attributes", {}).get("assetDeliveryState") or {}
        state = delivery.get("state")
        if state in ("COMPLETE", "FAILED"):
            errs = [e.get("code") or e.get("description") for e in delivery.get("errors") or []]
            print(f"review screenshot {owner_id} delivery={state}{' errors=' + ', '.join(errs) if errs else ''}")
            return
    print(f"review screenshot {owner_id} delivery still {state} after two minutes")


def ensure_review_assets(sub_id):
    status, payload = call("GET", f"/v1/subscriptions/{sub_id}")
    if status == 200 and payload["data"]["attributes"].get("reviewNote") != REVIEW_NOTE:
        status, payload = call("PATCH", f"/v1/subscriptions/{sub_id}", {
            "data": {"type": "subscriptions", "id": sub_id, "attributes": {"reviewNote": REVIEW_NOTE}}
        })
        report(f"review note {sub_id}", status, payload)
    upload_review_shot("subscriptionAppStoreReviewScreenshots", "subscription", "subscriptions", sub_id,
                       f"/v1/subscriptions/{sub_id}/appStoreReviewScreenshot")


def ensure_lifetime_review_assets(iap_id):
    status, payload = call("GET", f"/v2/inAppPurchases/{iap_id}")
    if status == 200 and payload["data"]["attributes"].get("reviewNote") != REVIEW_NOTE:
        status, payload = call("PATCH", f"/v2/inAppPurchases/{iap_id}", {
            "data": {"type": "inAppPurchases", "id": iap_id, "attributes": {"reviewNote": REVIEW_NOTE}}
        })
        report(f"lifetime review note", status, payload)
    upload_review_shot("inAppPurchaseAppStoreReviewScreenshots", "inAppPurchaseV2", "inAppPurchases", iap_id,
                       f"/v2/inAppPurchases/{iap_id}/appStoreReviewScreenshot")


# --- Lifetime: a non-consumable in-app purchase -------------------------------------------

def ensure_lifetime(app_id):
    for item, _ in pages(f"/v1/apps/{app_id}/inAppPurchasesV2?limit=200"):
        if item["attributes"].get("productId") == LIFETIME["productId"]:
            print(f"lifetime exists id={item['id']} state={item['attributes'].get('state')}")
            return item["id"]
    status, payload = call(
        "POST",
        "/v2/inAppPurchases",
        {
            "data": {
                "type": "inAppPurchases",
                "attributes": {
                    "name": LIFETIME["name"],
                    "productId": LIFETIME["productId"],
                    "inAppPurchaseType": "NON_CONSUMABLE",
                    "familySharable": False,
                },
                "relationships": {"app": {"data": {"type": "apps", "id": app_id}}},
            }
        },
    )
    if not report("lifetime create", status, payload):
        return None
    print(f"lifetime created id={payload['data']['id']}")
    return payload["data"]["id"]


def ensure_lifetime_localizations(iap_id):
    existing = {item["attributes"].get("locale"): item
                for item, _ in pages(f"/v2/inAppPurchases/{iap_id}/inAppPurchaseLocalizations?limit=50")}
    for locale, (name, description) in LIFETIME["localizations"].items():
        item = existing.get(locale)
        if item:
            attrs = item["attributes"]
            if attrs.get("name") == name and attrs.get("description") == description:
                print(f"lifetime localization current locale={locale}")
                continue
            status, payload = call(
                "PATCH",
                f"/v1/inAppPurchaseLocalizations/{item['id']}",
                {"data": {"type": "inAppPurchaseLocalizations", "id": item["id"],
                          "attributes": {"name": name, "description": description}}},
            )
            report(f"lifetime localization update {locale}", status, payload)
            continue
        status, payload = call(
            "POST",
            "/v1/inAppPurchaseLocalizations",
            {
                "data": {
                    "type": "inAppPurchaseLocalizations",
                    "attributes": {"locale": locale, "name": name, "description": description},
                    "relationships": {"inAppPurchaseV2": {"data": {"type": "inAppPurchases", "id": iap_id}}},
                }
            },
        )
        report(f"lifetime localization create {locale}", status, payload)


def iap_price_point(iap_id, territory, target, exact):
    want = float(target)
    best = None
    for item, _ in pages(f"/v2/inAppPurchases/{iap_id}/pricePoints?filter[territory]={territory}&limit=200"):
        try:
            price = float(item["attributes"].get("customerPrice"))
        except (TypeError, ValueError):
            continue
        if exact and item["attributes"].get("customerPrice") == target:
            return item["id"], price
        gap = abs(price - want)
        if not exact and (best is None or gap < best[0]):
            best = (gap, item["id"], price)
    return (best[1], best[2]) if best else None


def ensure_lifetime_prices(iap_id):
    """Base price in the US, Apple's equalised price elsewhere, hand-set local prices.
    Posting a schedule replaces the previous one, so this is safe to repeat."""
    base = iap_price_point(iap_id, BASE_TERRITORY, LIFETIME["price"], exact=True)
    if base is None:
        print(f"lifetime price error: no {BASE_TERRITORY} price point {LIFETIME['price']}")
        return
    manual = [(BASE_TERRITORY, base[0], base[1])]
    for territory, target in (LIFETIME.get("local") or {}).items():
        found = iap_price_point(iap_id, territory, target, exact=False)
        if found:
            manual.append((territory, found[0], found[1]))
    included = []
    refs = []
    for index, (territory, point_id, price) in enumerate(manual):
        local_id = f"${{price{index}}}"
        refs.append({"type": "inAppPurchasePrices", "id": local_id})
        included.append({
            "type": "inAppPurchasePrices",
            "id": local_id,
            "attributes": {"startDate": None},
            "relationships": {
                "inAppPurchaseV2": {"data": {"type": "inAppPurchases", "id": iap_id}},
                "inAppPurchasePricePoint": {"data": {"type": "inAppPurchasePricePoints", "id": point_id}},
            },
        })
        print(f"lifetime price {territory} -> {price}")
    status, payload = call(
        "POST",
        "/v1/inAppPurchasePriceSchedules",
        {
            "data": {
                "type": "inAppPurchasePriceSchedules",
                "relationships": {
                    "inAppPurchase": {"data": {"type": "inAppPurchases", "id": iap_id}},
                    "baseTerritory": {"data": {"type": "territories", "id": BASE_TERRITORY}},
                    "manualPrices": {"data": refs},
                },
            },
            "included": included,
        },
    )
    report("lifetime price schedule", status, payload)


def ensure_lifetime_availability(iap_id):
    status, payload = call("GET", f"/v2/inAppPurchases/{iap_id}/inAppPurchaseAvailability")
    if status == 200 and payload.get("data"):
        print("lifetime availability exists")
        return
    territories = all_territories()
    status, payload = call(
        "POST",
        "/v1/inAppPurchaseAvailabilities",
        {
            "data": {
                "type": "inAppPurchaseAvailabilities",
                "attributes": {"availableInNewTerritories": True},
                "relationships": {
                    "inAppPurchase": {"data": {"type": "inAppPurchases", "id": iap_id}},
                    "availableTerritories": {"data": [{"type": "territories", "id": t} for t in territories]},
                },
            }
        },
    )
    if report("lifetime availability create", status, payload):
        print(f"lifetime availability territories={len(territories)}")


def summarize_lifetime(iap_id):
    status, payload = call("GET", f"/v2/inAppPurchases/{iap_id}")
    if status == 200:
        attrs = payload["data"]["attributes"]
        print(f"SUMMARY product={attrs.get('productId')} id={iap_id} type={attrs.get('inAppPurchaseType')} "
              f"state={attrs.get('state')}")
    else:
        report("lifetime summary", status, payload)
    locs = list(pages(f"/v2/inAppPurchases/{iap_id}/inAppPurchaseLocalizations?limit=50"))
    print(f"SUMMARY lifetime localizations={[(l['attributes'].get('locale'), l['attributes'].get('state')) for l, _ in locs]}")
    status, payload = call("GET", f"/v2/inAppPurchases/{iap_id}/iapPriceSchedule?include=manualPrices,baseTerritory")
    manual = [inc for inc in (payload.get("included") or []) if inc.get("type") == "inAppPurchasePrices"]
    print(f"SUMMARY lifetime price schedule HTTP {status} manualPrices={len(manual)}")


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
    # NAMES_ONLY=1: only the shown names and descriptions, nothing about prices, trial,
    # availability or review assets (used for the 1.1 rename to Yorgan).
    names_only = os.environ.get("NAMES_ONLY") == "1"
    ids = []
    for product in PRODUCTS:
        print(f"--- {product['productId']}")
        sub_id = ensure_subscription(group_id, product)
        if sub_id is None:
            continue
        ids.append((sub_id, product))
        ensure_localization(sub_id, product)
        if names_only:
            continue
        ensure_availability(sub_id, product)
        ensure_prices(sub_id, product)
        ensure_local_prices(sub_id, product)
        ensure_trial(sub_id, product)
        ensure_review_assets(sub_id)
    print(f"--- {LIFETIME['productId']}")
    iap_id = ensure_lifetime(app_id)
    if iap_id:
        ensure_lifetime_localizations(iap_id)
    if iap_id and not names_only:
        ensure_lifetime_availability(iap_id)
        ensure_lifetime_prices(iap_id)
        ensure_lifetime_review_assets(iap_id)
    print("=== final state")
    for sub_id, product in ids:
        summarize(sub_id, product)
    if iap_id:
        summarize_lifetime(iap_id)
    return 0


if __name__ == "__main__":
    sys.exit(main())
