"""Fill the App Store listing for Yorgan (formerly Footfall) from Brand/app-store and the framed
screenshots. Version 1.1: also "What's New" from whats_new.txt.
Nothing here is public until the version is submitted and released.

Sets per store language (LOCALES): name, subtitle, privacy URL, description, keywords,
promotional text, support and marketing URLs and the 6.9-inch screenshots. Once per app:
categories, review notes and contact (English), a free app price and the age rating
answers. Safe to re-run: it updates what exists and replaces the screenshots in each set.
A language without its own screenshots shows the English ones.

Reads ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_PATH, SHOTS_DIR (framed PNGs in one folder per
language, e.g. framed/en, framed/tr), and optionally REVIEW_PHONE. Never prints the key values.
"""
import hashlib
import os
import sys
import time
from pathlib import Path

import requests

sys.path.insert(0, str(Path(__file__).parent))
from asc_subscriptions import call, errors, find_app, pages, review_phone  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
# App Store locale -> (copy folder under Brand/app-store, screenshot folder under SHOTS_DIR).
# The first one is the primary language.
# en-GB and es-MX matter beyond their own countries: Germany, France, Spain, Turkey and most
# other storefronts also index en-GB keywords, and the US storefront indexes es-MX.
LOCALES = {
    "en-US": ("en-US", "en"),
    "en-GB": ("en-GB", "en"),
    "tr": ("tr", "tr"),
    "de-DE": ("de-DE", "de"),
    "fr-FR": ("fr-FR", "fr"),
    "es-ES": ("es-ES", "es"),
    "es-MX": ("es-MX", "es"),
    "ja": ("ja", "ja"),
}
PRIMARY = "en-US"
VERSION = "1.2.1"
SITE = "https://keremsek99-wq.github.io/footfall-ios"


def text(name, locale=PRIMARY):
    return (ROOT / "Brand/app-store" / LOCALES[locale][0] / name).read_text().strip()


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


def wait_for_app_info(app_id, tries=6, delay=5):
    """The editable app info appears only once a new version exists, sometimes a moment later."""
    for attempt in range(tries):
        info_id = editable_app_info(app_id)
        if info_id:
            return info_id
        if attempt < tries - 1:
            time.sleep(delay)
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


def set_info_localization(info_id, locale):
    """True when the name was written, False when it was not."""
    found = None
    for item, _ in pages(f"/v1/appInfos/{info_id}/appInfoLocalizations"):
        if item["attributes"].get("locale") == locale:
            found = item["id"]
    attributes = {
        "name": text("name.txt", locale),
        "subtitle": text("subtitle.txt", locale),
        "privacyPolicyUrl": f"{SITE}/privacy.html",
    }
    if found is None:
        status, payload = call("POST", "/v1/appInfoLocalizations", {
            "data": {
                "type": "appInfoLocalizations",
                "attributes": {"locale": locale, **attributes},
                "relationships": {"appInfo": {"data": {"type": "appInfos", "id": info_id}}},
            }
        })
        if show(f"{locale} name, subtitle, privacy URL (new)", status, payload):
            return True
        # The name may be taken. Create the language without it; the next run sets the rest.
        attributes.pop("name")
        status, payload = call("POST", "/v1/appInfoLocalizations", {
            "data": {
                "type": "appInfoLocalizations",
                "attributes": {"locale": locale, **attributes},
                "relationships": {"appInfo": {"data": {"type": "appInfos", "id": info_id}}},
            }
        })
        show(f"{locale} subtitle, privacy URL (new, name not set)", status, payload)
        return False
    status, payload = call("PATCH", f"/v1/appInfoLocalizations/{found}", {
        "data": {"type": "appInfoLocalizations", "id": found, "attributes": attributes}
    })
    if show(f"{locale} name, subtitle, privacy URL", status, payload):
        return True
    # The name may be taken. Keep the current name and set the rest.
    attributes.pop("name")
    status, payload = call("PATCH", f"/v1/appInfoLocalizations/{found}", {
        "data": {"type": "appInfoLocalizations", "id": found, "attributes": attributes}
    })
    show(f"{locale} subtitle, privacy URL (name kept)", status, payload)
    return False


def set_age_rating(info_id):
    status, payload = call("GET", f"/v1/appInfos/{info_id}/ageRatingDeclaration")
    if status != 200:
        show("age rating lookup", status, payload)
        return
    declaration = payload["data"]["id"]
    live = payload["data"]["attributes"]
    none = "NONE"
    # The 2025 questionnaire (API 4.x). Footfall has none of these, except that its sleep
    # insight and research notes are wellness content.
    attributes = {
        "alcoholTobaccoOrDrugUseOrReferences": none,
        "contests": none,
        "gamblingSimulated": none,
        "gunsOrOtherWeapons": none,
        "horrorOrFearThemes": none,
        "matureOrSuggestiveThemes": none,
        "medicalOrTreatmentInformation": none,
        "profanityOrCrudeHumor": none,
        "sexualContentGraphicAndNudity": none,
        "sexualContentOrNudity": none,
        "violenceCartoonOrFantasy": none,
        "violenceRealistic": none,
        "violenceRealisticProlongedGraphicOrSadistic": none,
        "advertising": False,
        "ageAssurance": False,
        "gambling": False,
        "healthOrWellnessTopics": True,
        "lootBox": False,
        "messagingAndChat": False,
        "parentalControls": False,
        "socialMedia": False,
        "unrestrictedWebAccess": False,
        "userGeneratedContent": False,
    }
    known = {k: v for k, v in attributes.items() if k in live}
    status, payload = call("PATCH", f"/v1/ageRatingDeclarations/{declaration}", {
        "data": {"type": "ageRatingDeclarations", "id": declaration, "attributes": known}
    })
    show("age rating", status, payload)
    # Questions Apple added after this list: try "no", as a flag and then as a level.
    optional = ("override", "url", "kidsageband", "grac", "socialmediaagerestricted")
    for key, value in live.items():
        if value is not None or key in attributes or any(o in key.lower() for o in optional):
            continue
        for answer in (False, none):
            status, payload = call("PATCH", f"/v1/ageRatingDeclarations/{declaration}", {
                "data": {"type": "ageRatingDeclarations", "id": declaration, "attributes": {key: answer}}
            })
            if status == 200:
                print(f"age rating {key} = {answer} (new question; check its wording in App Store Connect)")
                break
        else:
            show(f"age rating {key}", status, payload)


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


COPYRIGHT = "2026 Kerem Şekerci"


def set_release_type(version_id):
    """Approval does not publish; the release goes out when we press it. Also the copyright
    line, which App Review requires."""
    status, payload = call("PATCH", f"/v1/appStoreVersions/{version_id}", {
        "data": {"type": "appStoreVersions", "id": version_id,
                 "attributes": {"releaseType": "MANUAL", "copyright": COPYRIGHT}}
    })
    show("release type manual, copyright", status, payload)


def set_version_string(version_id, current):
    if current == VERSION:
        return
    status, payload = call("PATCH", f"/v1/appStoreVersions/{version_id}", {
        "data": {"type": "appStoreVersions", "id": version_id, "attributes": {"versionString": VERSION}}
    })
    show(f"version {current} -> {VERSION}", status, payload)


def version_localization(version_id, locale):
    for item, _ in pages(f"/v1/appStoreVersions/{version_id}/appStoreVersionLocalizations"):
        if item["attributes"].get("locale") == locale:
            return item["id"]
    status, payload = call("POST", "/v1/appStoreVersionLocalizations", {
        "data": {
            "type": "appStoreVersionLocalizations",
            "attributes": {"locale": locale},
            "relationships": {"appStoreVersion": {"data": {"type": "appStoreVersions", "id": version_id}}},
        }
    })
    return payload["data"]["id"] if show(f"{locale} create localization", status, payload) else None


def set_version_copy(localization_id, locale):
    status, payload = call("PATCH", f"/v1/appStoreVersionLocalizations/{localization_id}", {
        "data": {
            "type": "appStoreVersionLocalizations",
            "id": localization_id,
            "attributes": {
                "description": text("description.txt", locale),
                "keywords": text("keywords.txt", locale),
                "promotionalText": text("promotional_text.txt", locale),
                **({"whatsNew": text("whats_new.txt", locale)}
                   if (ROOT / "Brand/app-store" / LOCALES[locale][0] / "whats_new.txt").exists() else {}),
                "supportUrl": SITE + "/",
                "marketingUrl": SITE + "/",
            },
        }
    })
    show(f"{locale} description, keywords, promo, URLs", status, payload)


def set_review_detail(version_id, app_id=None):
    attributes = {
        "contactFirstName": "Kerem",
        "contactLastName": "Sekerci",
        "contactEmail": "kerem_sekerci@hotmail.com",
        "demoAccountRequired": False,
        "notes": text("review_notes.txt"),
    }
    phone = review_phone(app_id)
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
        print("review contact phone: none found")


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
    # The version comes first: without one that is being prepared there is no editable app info,
    # and the names and subtitles would be skipped (1.2.1, 25.12.2026).
    version_id, current = editable_version(app_id)
    if version_id is None:
        return 1
    failed = False
    info_id = wait_for_app_info(app_id)
    if info_id:
        set_categories(info_id)
        for locale in LOCALES:
            if not set_info_localization(info_id, locale):
                failed = True
        set_age_rating(info_id)
    else:
        print("no editable app info: names and subtitles were NOT written")
        failed = True
    ensure_free(app_id)
    set_version_string(version_id, current)
    set_release_type(version_id)
    shots = os.environ.get("SHOTS_DIR")
    for locale, (_, shots_lang) in LOCALES.items():
        localization_id = version_localization(version_id, locale)
        if localization_id is None:
            failed = True
            continue
        set_version_copy(localization_id, locale)
        folder = Path(shots) / shots_lang if shots else None
        if folder and folder.is_dir() and any(folder.glob("*.png")):
            set_id = screenshot_set(localization_id)
            if set_id:
                upload_screenshots(set_id, folder)
        elif shots:
            print(f"{locale}: no screenshots in {folder}, the English ones are shown")
    set_review_detail(version_id, app_id)
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
