"""Release readiness for the January 2027 App Store submission. Read-only: changes nothing.

Lists what App Store Connect still needs before Footfall 1.0 can go to App Review: the
version and its languages, screenshots, build, review contact, app information, price,
and the subscriptions and lifetime purchase. Ends with READY or the list of blockers.

App Privacy answers and export compliance are not in the API; they are listed as checks
to do by hand. Reads ASC_KEY_ID, ASC_ISSUER_ID and ASC_KEY_PATH; never prints them.
"""
import os
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
from asc_subscriptions import LIFETIME, PRODUCTS, call, find_app, pages  # noqa: E402

VERSION = "1.0"
LOCALES = ["en-US", "en-GB", "tr", "de-DE", "fr-FR", "es-ES", "es-MX", "ja"]
SCREEN = "APP_IPHONE_67"

blockers = []
notes = []


def block(text):
    blockers.append(text)
    print(f"BLOCKER {text}")


def note(text):
    notes.append(text)
    print(f"NOTE {text}")


def ok(text):
    print(f"OK {text}")


def get(path):
    status, payload = call("GET", path)
    return payload if status == 200 else None


def check_version(app_id):
    versions = [item for item, _ in pages(f"/v1/apps/{app_id}/appStoreVersions?filter[platform]=IOS&limit=20")]
    for item in versions:
        a = item["attributes"]
        print(f"version {a.get('versionString')} state={a.get('appStoreState')} release={a.get('releaseType')}")
    version = next((v for v in versions if v["attributes"].get("versionString") == VERSION), None)
    if version is None:
        block(f"no App Store version {VERSION} yet: run asc-register -> metadata")
        return None
    a = version["attributes"]
    if a.get("appStoreState") not in ("PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED"):
        note(f"version {VERSION} is {a.get('appStoreState')}, not editable")
    if a.get("releaseType") != "MANUAL":
        note(f"release type is {a.get('releaseType')}; MANUAL keeps the release date in our hands")
    if not (a.get("copyright") or "").strip():
        block("no copyright line on the version")
    else:
        ok(f"copyright {a.get('copyright')!r}")
    vid = version["id"]

    build = get(f"/v1/appStoreVersions/{vid}/build")
    if build and build.get("data"):
        b = build["data"]["attributes"]
        ok(f"build attached: {b.get('version')} ({b.get('processingState')})")
    else:
        block("no build attached to the version")

    found = {}
    for loc, _ in pages(f"/v1/appStoreVersions/{vid}/appStoreVersionLocalizations?limit=50"):
        found[loc["attributes"].get("locale")] = loc
    for locale in LOCALES:
        loc = found.get(locale)
        if loc is None:
            block(f"{locale}: no version localization")
            continue
        a = loc["attributes"]
        empty = [f for f in ("description", "keywords", "supportUrl") if not (a.get(f) or "").strip()]
        if empty:
            block(f"{locale}: empty {', '.join(empty)}")
        sets = [s for s, _ in pages(f"/v1/appStoreVersionLocalizations/{loc['id']}/appScreenshotSets?limit=50")]
        shots = 0
        failed = []
        for s in sets:
            if s["attributes"].get("screenshotDisplayType") == SCREEN:
                for x, _ in pages(f"/v1/appScreenshotSets/{s['id']}/appScreenshots?limit=50"):
                    delivery = x["attributes"].get("assetDeliveryState") or {}
                    if delivery.get("state") == "COMPLETE":
                        shots += 1
                    else:
                        codes = [e.get("code") for e in delivery.get("errors") or []]
                        failed.append(f"{x['attributes'].get('fileName')} {delivery.get('state')} {' '.join(c for c in codes if c)}".strip())
        if failed:
            block(f"{locale}: screenshots not accepted: {'; '.join(failed)}")
        if shots:
            ok(f"{locale}: copy and {shots} screenshots")
        elif locale == "en-US":
            block("en-US: no 6.9-inch screenshots (the primary language needs them)")
        else:
            note(f"{locale}: no own screenshots, English ones are shown")

    detail = get(f"/v1/appStoreVersions/{vid}/appStoreReviewDetail")
    if detail and detail.get("data"):
        a = detail["data"]["attributes"]
        missing = [f for f in ("contactFirstName", "contactLastName", "contactEmail", "contactPhone", "notes")
                   if not a.get(f)]
        if missing:
            block(f"review details missing {', '.join(missing)}")
        else:
            ok("review contact and notes")
    else:
        block("no App Review details on the version")
    return vid


def check_app_info(app_id):
    infos = [item for item, _ in pages(f"/v1/apps/{app_id}/appInfos")]
    info = next((i for i in infos if i["attributes"].get("appStoreState") not in ("READY_FOR_SALE", "REPLACED_WITH_NEW_INFO")), None)
    info = info or (infos[0] if infos else None)
    if info is None:
        block("no app information")
        return
    iid = info["id"]
    category = get(f"/v1/appInfos/{iid}/primaryCategory")
    if category and category.get("data"):
        ok(f"primary category {category['data']['id']}")
    else:
        block("no primary category")
    rating = get(f"/v1/appInfos/{iid}/ageRatingDeclaration")
    if rating and rating.get("data"):
        # Overrides, URLs, the kids band, the Korean GRAC number and the social media age
        # question (asked only of social apps) are optional and stay empty for this app.
        optional = ("override", "url", "kidsageband", "grac", "socialmediaagerestricted")
        unanswered = [k for k, v in rating["data"]["attributes"].items()
                      if v is None and not any(o in k.lower() for o in optional)]
        if unanswered:
            block(f"age rating unanswered: {', '.join(sorted(unanswered))}")
        else:
            ok("age rating answered")
    else:
        block("no age rating declaration")
    found = {l["attributes"].get("locale"): l for l, _ in pages(f"/v1/appInfos/{iid}/appInfoLocalizations?limit=50")}
    for locale in LOCALES:
        loc = found.get(locale)
        if loc is None:
            block(f"{locale}: no name and subtitle")
            continue
        a = loc["attributes"]
        if not a.get("name") or not a.get("privacyPolicyUrl"):
            block(f"{locale}: name or privacy URL empty")
        else:
            ok(f"{locale}: {a.get('name')!r} / {a.get('subtitle')!r}")


def check_availability(app_id):
    availability = get(f"/v1/apps/{app_id}/appAvailabilityV2")
    if not (availability and availability.get("data")):
        block("no app availability: choose countries in Pricing and Availability")
        return
    count = 0
    china = None
    for item, _ in pages(f"/v2/appAvailabilities/{availability['data']['id']}/territoryAvailabilities?include=territory&limit=200"):
        rel = (item.get("relationships", {}).get("territory", {}).get("data") or {}).get("id")
        if item["attributes"].get("available"):
            count += 1
        if rel == "CHN":
            china = item["attributes"].get("available")
    ok(f"available in {count} countries or regions")
    if china:
        note("China mainland is on: it needs an ICP filing and the new security assessment")


def check_price(app_id):
    schedule = get(f"/v1/apps/{app_id}/appPriceSchedule?include=manualPrices")
    prices = [i for i in (schedule or {}).get("included") or [] if i.get("type") == "appPrices"]
    if prices:
        ok("app price set (free)")
    else:
        block("no app price: run asc-register -> metadata (sets free)")


def detail(text):
    print(f"DETAIL {text}")


def describe_shot(payload):
    data = (payload or {}).get("data")
    if not data:
        return "none"
    a = data["attributes"]
    delivery = a.get("assetDeliveryState") or {}
    size = a.get("imageAsset") or {}
    errs = [e.get("description") or e.get("code") for e in delivery.get("errors") or []]
    return (f"{a.get('fileName')} {size.get('width')}x{size.get('height')} "
            f"delivery={delivery.get('state')}{' errors=' + '; '.join(errs) if errs else ''}")


def diagnose_subscription(sub, group_id):
    """What a subscription that is not ready to submit still lacks, as far as the API shows."""
    sid = sub["id"]
    a = sub["attributes"]
    detail(f"{a.get('productId')}: period={a.get('subscriptionPeriod')} groupLevel={a.get('groupLevel')} "
           f"reviewNote={'set' if a.get('reviewNote') else 'EMPTY'} familySharable={a.get('familySharable')}")
    detail(f"  review screenshot: {describe_shot(get(f'/v1/subscriptions/{sid}/appStoreReviewScreenshot'))}")
    for loc, _ in pages(f"/v1/subscriptions/{sid}/subscriptionLocalizations?limit=50"):
        la = loc["attributes"]
        detail(f"  localization {la.get('locale')}: state={la.get('state')} "
               f"name={len(la.get('name') or '')}ch description={len(la.get('description') or '')}ch")
    prices = [p for p, _ in pages(f"/v1/subscriptions/{sid}/prices?limit=200")]
    detail(f"  prices: {len(prices)} territories")
    availability = get(f"/v1/subscriptions/{sid}/subscriptionAvailability?include=availableTerritories")
    if availability and availability.get("data"):
        territories = [i for i in availability.get("included") or [] if i.get("type") == "territories"]
        detail(f"  availability: newTerritories={availability['data']['attributes'].get('availableInNewTerritories')} "
               f"territories(first page)={len(territories)}")
    else:
        detail("  availability: NONE")
    for loc, _ in pages(f"/v1/subscriptionGroups/{group_id}/subscriptionGroupLocalizations?limit=50"):
        la = loc["attributes"]
        detail(f"  group localization {la.get('locale')}: state={la.get('state')} name={la.get('name')!r}")


def diagnose_iap(item):
    iid = item["id"]
    a = item["attributes"]
    detail(f"{a.get('productId')}: type={a.get('inAppPurchaseType')} reviewNote={'set' if a.get('reviewNote') else 'EMPTY'} "
           f"familySharable={a.get('familySharable')}")
    detail(f"  review screenshot: {describe_shot(get(f'/v2/inAppPurchases/{iid}/appStoreReviewScreenshot'))}")
    for loc, _ in pages(f"/v2/inAppPurchases/{iid}/inAppPurchaseLocalizations?limit=50"):
        la = loc["attributes"]
        detail(f"  localization {la.get('locale')}: state={la.get('state')} "
               f"name={len(la.get('name') or '')}ch description={len(la.get('description') or '')}ch")
    schedule = get(f"/v2/inAppPurchases/{iid}/iapPriceSchedule?include=manualPrices")
    manual = [i for i in (schedule or {}).get("included") or [] if i.get("type") == "inAppPurchasePrices"]
    detail(f"  price schedule: {'present' if schedule and schedule.get('data') else 'NONE'} manualPrices={len(manual)}")
    availability = get(f"/v2/inAppPurchases/{iid}/inAppPurchaseAvailability")
    detail(f"  availability: {'present' if availability and availability.get('data') else 'NONE'}")


def check_products(app_id):
    wanted = {p["productId"] for p in PRODUCTS}
    groups = (get(f"/v1/apps/{app_id}/subscriptionGroups?limit=50") or {}).get("data") or []
    seen = set()
    for group in groups:
        for sub, _ in pages(f"/v1/subscriptionGroups/{group['id']}/subscriptions?limit=50"):
            a = sub["attributes"]
            pid = a.get("productId")
            seen.add(pid)
            state = a.get("state")
            shot = get(f"/v1/subscriptions/{sub['id']}/appStoreReviewScreenshot")
            has_shot = "delivery=COMPLETE" in describe_shot(shot)
            line = f"{pid}: state={state} reviewScreenshot={has_shot}"
            if state in ("READY_TO_SUBMIT", "WAITING_FOR_REVIEW", "IN_REVIEW", "APPROVED"):
                ok(line)
            else:
                block(line)
                diagnose_subscription(sub, group["id"])
    for pid in sorted(wanted - seen):
        block(f"{pid}: missing")
    for item, _ in pages(f"/v1/apps/{app_id}/inAppPurchasesV2?limit=200"):
        a = item["attributes"]
        if a.get("productId") != LIFETIME["productId"]:
            continue
        shot = get(f"/v2/inAppPurchases/{item['id']}/appStoreReviewScreenshot")
        line = f"{a.get('productId')}: state={a.get('state')} reviewScreenshot={'delivery=COMPLETE' in describe_shot(shot)}"
        if a.get("state") in ("READY_TO_SUBMIT", "WAITING_FOR_REVIEW", "IN_REVIEW", "APPROVED"):
            ok(line)
        else:
            block(line)
            diagnose_iap(item)
        break
    else:
        block(f"{LIFETIME['productId']}: missing")


def check_builds(app_id):
    status, payload = call(
        "GET", f"/v1/builds?filter[app]={app_id}&sort=-uploadedDate&limit=3&include=preReleaseVersion"
    )
    if status != 200:
        block(f"build list HTTP {status}")
        return
    versions = {i["id"]: i["attributes"].get("version") for i in payload.get("included") or []
                if i.get("type") == "preReleaseVersions"}
    for build in payload.get("data") or []:
        a = build["attributes"]
        pre = (build.get("relationships", {}).get("preReleaseVersion", {}).get("data") or {}).get("id")
        print(f"build {versions.get(pre, '?')} ({a.get('version')}) {a.get('processingState')} "
              f"uploaded={a.get('uploadedDate', '')[:10]} encryption={a.get('usesNonExemptEncryption')}")


def main():
    missing = [n for n in ("ASC_KEY_ID", "ASC_ISSUER_ID", "ASC_KEY_PATH") if not os.environ.get(n)]
    if missing:
        print("missing " + ", ".join(missing))
        return 1
    app_id = find_app()
    if app_id is None:
        return 1
    print("--- version")
    check_version(app_id)
    print("--- app information")
    check_app_info(app_id)
    print("--- availability and price")
    check_availability(app_id)
    check_price(app_id)
    print("--- purchases")
    check_products(app_id)
    print("--- builds")
    check_builds(app_id)
    print("--- by hand (not in the API)")
    note("App Privacy: 'Data Not Collected' published (done 09.12.2026); recheck if HealthKit wording changed")
    note("first subscriptions and the lifetime purchase go to review together with version 1.0")
    print("=== RESULT")
    if blockers:
        print(f"NOT READY: {len(blockers)} blocker(s)")
        for b in blockers:
            print(f"  - {b}")
    else:
        print("READY for App Review")
    return 0


if __name__ == "__main__":
    sys.exit(main())
