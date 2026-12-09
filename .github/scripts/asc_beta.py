"""External TestFlight beta for Footfall (product spec, Faz 1).

BETA_STEP=setup  (default) the "Beta" group with a public link (50 testers), test information in
                 English and Turkish, and the beta review contact. Adds no build: testers see nothing.
BETA_STEP=submit also adds the newest processed build to the group, writes "What to Test" and
                 sends the build to beta review. Only after G0 has passed.

Reads ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_PATH and REVIEW_PHONE. Never prints them.
Safe to re-run: every step looks up what exists first.
"""
import os
import sys

sys.path.insert(0, os.path.dirname(__file__))
from asc_subscriptions import call, find_app, pages, report  # noqa: E402

GROUP = "Beta"
TESTER_LIMIT = 50
PRIVACY_URL = "https://keremsek99-wq.github.io/footfall-ios/privacy.html"
FEEDBACK_EMAIL = "kerem_sekerci@hotmail.com"

TEST_INFO = {
    "en-US": {
        "description": (
            "Footfall is an alarm that ends when your feet are on the floor: walk, turn on the light or "
            "scan an anchor to stop it. Use it as your real alarm for a week. Tell us about any morning it "
            "did not ring, rang late, or could not be stopped."
        ),
        "whatsNew": (
            "Use Footfall as your only alarm for 7 mornings. Report at once if an alarm did not ring, rang "
            "late or could not be stopped (screenshot + time). Also tell us which mission you used and "
            "how long getting up took."
        ),
    },
    "tr": {
        "description": (
            "Footfall, ayakların yere bastığında biten bir alarm: durdurmak için yürü, ışığı aç ya da "
            "çapanı tara. Bir hafta boyunca gerçek alarmın olarak kullan. Çalmayan, geç çalan ya da "
            "durdurulamayan her sabahı bize yaz."
        ),
        "whatsNew": (
            "Footfall'u 7 sabah tek alarmın olarak kullan. Alarm çalmazsa, geç çalarsa ya da "
            "durdurulamazsa hemen bildir (ekran görüntüsü + saat). Hangi görevi kullandığını ve kalkmanın "
            "ne kadar sürdüğünü de yaz."
        ),
    },
}

REVIEW_NOTES = (
    "Footfall schedules alarms with AlarmKit. To test: finish the five onboarding steps and hold the "
    "button on the last one; the first alarm is free and is armed then. When it rings, tap Stop and walk "
    "about 40 steps (or turn on a light) to end it. No account or sign-in is needed."
)


def ensure_group(app_id):
    for item, _ in pages(f"/v1/apps/{app_id}/betaGroups?limit=50"):
        if item["attributes"].get("name") == GROUP:
            print(f"group exists id={item['id']} publicLink={item['attributes'].get('publicLinkEnabled')}")
            return item
    status, payload = call("POST", "/v1/betaGroups", {
        "data": {
            "type": "betaGroups",
            "attributes": {
                "name": GROUP,
                "publicLinkEnabled": True,
                "publicLinkLimitEnabled": True,
                "publicLinkLimit": TESTER_LIMIT,
                "feedbackEnabled": True,
            },
            "relationships": {"app": {"data": {"type": "apps", "id": app_id}}},
        }
    })
    if not report("group create", status, payload):
        return None
    print(f"group created id={payload['data']['id']}")
    return payload["data"]


def ensure_test_info(app_id):
    existing = {item["attributes"].get("locale"): item
                for item, _ in pages(f"/v1/apps/{app_id}/betaAppLocalizations?limit=50")}
    for locale, info in TEST_INFO.items():
        attributes = {"description": info["description"], "feedbackEmail": FEEDBACK_EMAIL,
                      "privacyPolicyUrl": PRIVACY_URL}
        item = existing.get(locale)
        if item:
            if all(item["attributes"].get(k) == v for k, v in attributes.items()):
                print(f"test information current locale={locale}")
                continue
            status, payload = call("PATCH", f"/v1/betaAppLocalizations/{item['id']}", {
                "data": {"type": "betaAppLocalizations", "id": item["id"], "attributes": attributes}
            })
            report(f"test information update {locale}", status, payload)
            continue
        status, payload = call("POST", "/v1/betaAppLocalizations", {
            "data": {
                "type": "betaAppLocalizations",
                "attributes": dict(attributes, locale=locale),
                "relationships": {"app": {"data": {"type": "apps", "id": app_id}}},
            }
        })
        report(f"test information create {locale}", status, payload)


def ensure_review_detail(app_id):
    status, payload = call("GET", f"/v1/apps/{app_id}/betaAppReviewDetail")
    if not report("beta review detail", status, payload):
        return
    detail = payload["data"]["id"]
    attributes = {
        "contactFirstName": "Kerem",
        "contactLastName": "Sekerci",
        "contactEmail": FEEDBACK_EMAIL,
        "demoAccountRequired": False,
        "notes": REVIEW_NOTES,
    }
    phone = os.environ.get("REVIEW_PHONE", "").strip()
    if phone:
        attributes["contactPhone"] = phone
    else:
        print("beta review phone: not set (REVIEW_PHONE secret is empty); beta review needs one")
    status, payload = call("PATCH", f"/v1/betaAppReviewDetails/{detail}", {
        "data": {"type": "betaAppReviewDetails", "id": detail, "attributes": attributes}
    })
    report("beta review detail update", status, payload)


def newest_build(app_id):
    status, payload = call(
        "GET",
        f"/v1/builds?filter[app]={app_id}&filter[processingState]=VALID&sort=-uploadedDate&limit=1"
        "&include=preReleaseVersion",
    )
    if not report("newest build", status, payload) or not payload.get("data"):
        return None
    build = payload["data"][0]
    version = next((i["attributes"].get("version") for i in payload.get("included") or []
                    if i.get("type") == "preReleaseVersions"), "?")
    print(f"newest build {version} ({build['attributes'].get('version')}) id={build['id']}")
    return build


def submit(app_id, group):
    build = newest_build(app_id)
    if not build:
        return
    status, payload = call("POST", f"/v1/betaGroups/{group['id']}/relationships/builds", {
        "data": [{"type": "builds", "id": build["id"]}]
    })
    report("add build to group", status, payload, ok=(200, 201, 204))
    existing = {item["attributes"].get("locale"): item
                for item, _ in pages(f"/v1/builds/{build['id']}/betaBuildLocalizations?limit=50")}
    for locale, info in TEST_INFO.items():
        item = existing.get(locale)
        if item:
            status, payload = call("PATCH", f"/v1/betaBuildLocalizations/{item['id']}", {
                "data": {"type": "betaBuildLocalizations", "id": item["id"],
                         "attributes": {"whatsNew": info["whatsNew"]}}
            })
        else:
            status, payload = call("POST", "/v1/betaBuildLocalizations", {
                "data": {
                    "type": "betaBuildLocalizations",
                    "attributes": {"locale": locale, "whatsNew": info["whatsNew"]},
                    "relationships": {"build": {"data": {"type": "builds", "id": build["id"]}}},
                }
            })
        report(f"what to test {locale}", status, payload)
    status, payload = call("POST", "/v1/betaAppReviewSubmissions", {
        "data": {
            "type": "betaAppReviewSubmissions",
            "relationships": {"build": {"data": {"type": "builds", "id": build["id"]}}},
        }
    })
    if status == 409:
        print("beta review: already submitted or approved for this build")
    else:
        report("beta review submit", status, payload)


def main():
    step = os.environ.get("BETA_STEP", "setup")
    app_id = find_app()
    if not app_id:
        return 1
    group = ensure_group(app_id)
    ensure_test_info(app_id)
    ensure_review_detail(app_id)
    if step == "submit" and group:
        submit(app_id, group)
    if group:
        status, payload = call("GET", f"/v1/betaGroups/{group['id']}")
        if status == 200:
            attrs = payload["data"]["attributes"]
            print(f"SUMMARY group={GROUP} publicLinkEnabled={attrs.get('publicLinkEnabled')} "
                  f"limit={attrs.get('publicLinkLimit')} link={'set' if attrs.get('publicLink') else 'none'}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
