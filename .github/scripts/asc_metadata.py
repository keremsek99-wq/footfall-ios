"""Not run before launch (spec: April 2027). Fill the App Store listing for Footfall from Brand/app-store and the framed screenshots.

Sets: categories, name, subtitle, privacy URL, description, keywords, promotional text,
support and marketing URLs, review notes and contact, a free app price, the age rating
answers, and the 6.9-inch screenshots. Safe to re-run: it updates what exists and replaces
the screenshots in the set.

Reads ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_PATH, SHOTS_DIR (framed PNGs), and optionally
REVIEW_PHONE. Never prints the key values.
"""
import hashlib
import os
import sys
from pathlib import Path

import requests

sys.path.insert(0, str(Path(__file__).parent))
from asc_subscriptions import call, errors, find_app, pages  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
COPY = ROOT / "Brand/app-store/en-US"
LOCALE = "en-US"
VERSION = "1.0"
SITE = "https://keremsek99-wq.github.io/footfall-ios"


def text(name):
    return (COPY / name).read_text().strip()


def show(label, status, payload, ok=(200, 201, 204)):
    print(f"{label}: HTTP {status}")
    if status not in ok:
        for line in errors(payload)[:3]:
            print(f"  error: {line}")
    return status in ok


def editable_app_info(app_id):
    for item, _ in pages(f"/v1/apps/{app_id}/appInfos"):
        state = item["attributes"].get("appStoreState") or item["attributes"].get("state")
        if state in (None, "PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "READY_FOR_REVIEW"):
            return item["id"]
    return None


def set_categories(info_id):
    status, payload = call("PATCH", f"/v1/appInfos/{info_id}", {
        "data": {
            "type": "appInfos",
            "id": info_id,
            "relationships": {
                "primaryCategory": {"data": {"type": "appCategories", "id": "LIFESTYLE"}},
                "secondaryCategory": {"data": {"type": "appCategories", "id": "HEALTH_AND_FITNESS"}},
            },
        }
    })
    show("categories", status, payload)


def set_info_localization(info_id):
    found = None
    for item, _ in pages(f"/v1/appInfos/{info_id}/appInfoLocalizations"):
        if item["attributes"].get("locale") == LOCALE:
            found = item["id"]
    attributes = {
        "name": text("name.txt"),
        "subtitle": text("subtitle.txt"),
        "privacyPolicyUrl": f"{SITE}/privacy.html",
    }
    status, payload = call("PATCH", f"/v1/appInfoLocalizations/{found}", {
        "data": {"type": "appInfoLocalizations", "id": found, "attributes": attributes}
    })
    if not show("name, subtitle, privacy URL", status, payload):
        # The name may be taken. Keep the current name and set the rest.
        attributes.pop("name")
        status, payload = call("PATCH", f"/v1/appInfoLocalizations/{found}", {
            "data": {"type": "appInfoLocalizations", "id": found, "attributes": attributes}
        })
        show("subtitle, privacy URL (name kept)", status, payload)


def set_age_rating(info_id):
    status, payload = call("GET", f"/v1/appInfos/{info_id}/ageRatingDeclaration")
    if status != 200:
        show("age rating lookup", status, payload)
        return
    declaration = payload["data"]["id"]
    none = "NONE"
    attributes = {
        "alcoholTobaccoOrDrugUseOrReferences": none,
        "contests": none,
        "gamblingSimulated": none,
        "horrorOrFearThemes": none,
        "matureOrSuggestiveThemes": none,
        "medicalOrTreatmentInformation": none,
        "profanityOrCrudeHumor": none,
        "sexualContentGraphicAndNudity": none,
        "sexualContentOrNudity": none,
        "violenceCartoonOrFantasy": none,
        "violenceRealistic": none,
        "violenceRealisticProlongedGraphicOrSadistic": none,
        "gambling": False,
        "unrestrictedWebAccess": False,
    }
    status, payload = call("PATCH", f"/v1/ageRatingDeclarations/{declaration}", {
        "data": {"type": "ageRatingDeclarations", "id": declaration, "attributes": attributes}
    })
    show("age rating", status, payload)


def editable_version(app_id):
    for item, _ in pages(f"/v1/apps/{app_id}/appStoreVersions?filter[platform]=IOS&limit=20"):
        state = item["attributes"].get("appStoreState")
        if state in ("PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED"):
            return item["id"], item["attributes"].get("versionString")
    status, payload = call("POST", "/v1/appStoreVersions", {
        "data": {
            "type": "appStoreVersions",
            "attributes": {"platform": "IOS", "versionString": VERSION},
            "relationships": {"app": {"data": {"type": "apps", "id": app_id}}},
        }
    })
    if show("create version", status, payload):
        return payload["data"]["id"], VERSION
    return None, None


def set_version_string(version_id, current):
    if current == VERSION:
        return
    status, payload = call("PATCH", f"/v1/appStoreVersions/{version_id}", {
        "data": {"type": "appStoreVersions", "id": version_id, "attributes": {"versionString": VERSION}}
    })
    show(f"version {current} -> {VERSION}", status, payload)


def version_localization(version_id):
    for item, _ in pages(f"/v1/appStoreVersions/{version_id}/appStoreVersionLocalizations"):
        if item["attributes"].get("locale") == LOCALE:
            return item["id"]
    status, payload = call("POST", "/v1/appStoreVersionLocalizations", {
        "data": {
            "type": "appStoreVersionLocalizations",
            "attributes": {"locale": LOCALE},
            "relationships": {"appStoreVersion": {"data": {"type": "appStoreVersions", "id": version_id}}},
        }
    })
    return payload["data"]["id"] if show("create localization", status, payload) else None


def set_version_copy(localization_id):
    status, payload = call("PATCH", f"/v1/appStoreVersionLocalizations/{localization_id}", {
        "data": {
            "type": "appStoreVersionLocalizations",
            "id": localization_id,
            "attributes": {
                "description": text("description.txt"),
                "keywords": text("keywords.txt"),
                "promotionalText": text("promotional_text.txt"),
                "supportUrl": SITE + "/",
                "marketingUrl": SITE + "/",
            },
        }
    })
    show("description, keywords, promo, URLs", status, payload)


def set_review_detail(version_id):
    attributes = {
        "contactFirstName": "Kerem",
        "contactLastName": "Sekerci",
        "contactEmail": "kerem_sekerci@hotmail.com",
        "demoAccountRequired": False,
        "notes": text("review_notes.txt"),
    }
    phone = os.environ.get("REVIEW_PHONE", "").strip()
    if phone:
        attributes["contactPhone"] = phone
    status, payload = call("GET", f"/v1/appStoreVersions/{version_id}/appStoreReviewDetail")
    if status == 200 and payload.get("data"):
        detail = payload["data"]["id"]
        status, payload = call("PATCH", f"/v1/appStoreReviewDetails/{detail}", {
            "data": {"type": "appStoreReviewDetails", "id": detail, "attributes": attributes}
        })
    else:
        status, payload = call("POST", "/v1/appStoreReviewDetails", {
            "data": {
                "type": "appStoreReviewDetails",
                "attributes": attributes,
                "relationships": {"appStoreVersion": {"data": {"type": "appStoreVersions", "id": version_id}}},
            }
        })
    show("review notes and contact", status, payload)
    if not phone:
        print("review contact phone: not set (REVIEW_PHONE secret is empty)")


def ensure_free(app_id):
    status, payload = call("GET", f"/v1/apps/{app_id}/appPriceSchedule?include=manualPrices")
    if status == 200 and payload.get("included"):
        print("app price: already set")
        return
    point = None
    for item, _ in pages(f"/v1/apps/{app_id}/appPricePoints?filter[territory]=USA&limit=200"):
        if float(item["attributes"].get("customerPrice") or 1) == 0:
            point = item["id"]
            break
    if point is None:
        print("app price: no free price point found")
        return
    status, payload = call("POST", "/v1/appPriceSchedules", {
        "data": {
            "type": "appPriceSchedules",
            "relationships": {
                "app": {"data": {"type": "apps", "id": app_id}},
                "baseTerritory": {"data": {"type": "territories", "id": "USA"}},
                "manualPrices": {"data": [{"type": "appPrices", "id": "${free}"}]},
            },
        },
        "included": [{
            "type": "appPrices",
            "id": "${free}",
            "attributes": {"startDate": None},
            "relationships": {"appPricePoint": {"data": {"type": "appPricePoints", "id": point}}},
        }],
    })
    show("app price free", status, payload)


def screenshot_set(localization_id, display="APP_IPHONE_67"):
    for item, _ in pages(f"/v1/appStoreVersionLocalizations/{localization_id}/appScreenshotSets"):
        if item["attributes"].get("screenshotDisplayType") == display:
            return item["id"]
    status, payload = call("POST", "/v1/appScreenshotSets", {
        "data": {
            "type": "appScreenshotSets",
            "attributes": {"screenshotDisplayType": display},
            "relationships": {"appStoreVersionLocalization": {
                "data": {"type": "appStoreVersionLocalizations", "id": localization_id}}},
        }
    })
    return payload["data"]["id"] if show("create screenshot set", status, payload) else None


def upload_screenshots(set_id, folder):
    for item, _ in pages(f"/v1/appScreenshotSets/{set_id}/appScreenshots"):
        status, payload = call("DELETE", f"/v1/appScreenshots/{item['id']}")
        show(f"remove old screenshot {item['attributes'].get('fileName')}", status, payload)
    files = sorted(Path(folder).glob("*.png"))
    if not files:
        print(f"no screenshots in {folder}")
        return
    for path in files:
        data = path.read_bytes()
        status, payload = call("POST", "/v1/appScreenshots", {
            "data": {
                "type": "appScreenshots",
                "attributes": {"fileName": path.name, "fileSize": len(data)},
                "relationships": {"appScreenshotSet": {"data": {"type": "appScreenshotSets", "id": set_id}}},
            }
        })
        if not show(f"reserve {path.name}", status, payload):
            continue
        shot = payload["data"]
        for op in shot["attributes"].get("uploadOperations") or []:
            chunk = data[op["offset"]: op["offset"] + op["length"]]
            headers = {h["name"]: h["value"] for h in op.get("requestHeaders") or []}
            response = requests.request(op["method"], op["url"], headers=headers, data=chunk, timeout=120)
            if response.status_code >= 300:
                print(f"  upload part HTTP {response.status_code}")
        status, payload = call("PATCH", f"/v1/appScreenshots/{shot['id']}", {
            "data": {
                "type": "appScreenshots",
                "id": shot["id"],
                "attributes": {"uploaded": True, "sourceFileChecksum": hashlib.md5(data).hexdigest()},
            }
        })
        show(f"commit {path.name}", status, payload)


def main():
    missing = [n for n in ("ASC_KEY_ID", "ASC_ISSUER_ID", "ASC_KEY_PATH") if not os.environ.get(n)]
    if missing:
        print("missing " + ", ".join(missing))
        return 1
    app_id = find_app()
    if app_id is None:
        return 1
    info_id = editable_app_info(app_id)
    if info_id:
        set_categories(info_id)
        set_info_localization(info_id)
        set_age_rating(info_id)
    else:
        print("no editable app info")
    ensure_free(app_id)
    version_id, current = editable_version(app_id)
    if version_id is None:
        return 1
    set_version_string(version_id, current)
    localization_id = version_localization(version_id)
    if localization_id is None:
        return 1
    set_version_copy(localization_id)
    set_review_detail(version_id)
    shots = os.environ.get("SHOTS_DIR")
    if shots:
        set_id = screenshot_set(localization_id)
        if set_id:
            upload_screenshots(set_id, shots)
    return 0


if __name__ == "__main__":
    sys.exit(main())
