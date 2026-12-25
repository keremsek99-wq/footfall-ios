"""Send version 1.1 of Yorgan to App Review, with the newest processed 1.1 build.

Steps: find the 1.1 version that is being prepared, keep its release manual (approval does
not publish; Kerem presses Release), attach the VALID 1.1 build with the CFBundleVersion in BUILD_NUMBER, send any purchase
that App Store Connect marks ready to submit (the renamed display names), then create a review
submission with the version and submit it. Prints each state. Never prints the key values.

Reads ASC_KEY_ID, ASC_ISSUER_ID and ASC_KEY_PATH. Run only after Kerem's approval: this is
the App Review submission itself (asc-register, task submit).
"""
import os
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
from asc_subscriptions import LIFETIME, call, errors, find_app, pages  # noqa: E402

VERSION = "1.2.1"
EDITABLE = ("PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED")


def show(label, status, payload, ok=(200, 201, 204)):
    print(f"{label}: HTTP {status}")
    if status not in ok:
        for line in errors(payload)[:4]:
            print(f"  error: {line}")
    return status in ok


def the_version(app_id):
    for item, _ in pages(f"/v1/apps/{app_id}/appStoreVersions?filter[platform]=IOS&limit=20"):
        attrs = item["attributes"]
        if attrs.get("versionString") == VERSION:
            return item["id"], attrs.get("appStoreState"), attrs.get("releaseType")
    return None, None, None


def newest_build(app_id):
    # BUILD_NUMBER pins the exact CFBundleVersion, so an older 1.1 build is never sent by mistake.
    wanted = os.environ.get("BUILD_NUMBER", "").strip()
    if not wanted.isdigit():
        print("BUILD_NUMBER is required (the CFBundleVersion to send, e.g. 27)")
        return None
    path = (f"/v1/builds?filter[app]={app_id}&filter[preReleaseVersion.version]={VERSION}"
            f"&filter[version]={wanted}&filter[processingState]=VALID&sort=-uploadedDate&limit=1")
    status, payload = call("GET", path)
    if not show("newest valid build", status, payload):
        return None
    data = payload.get("data") or []
    if not data:
        print(f"no processed {VERSION} ({wanted}) build yet")
        return None
    build = data[0]
    print(f"build {build['attributes'].get('version')} uploaded {build['attributes'].get('uploadedDate')}")
    return build["id"]


def submit_ready_purchases(app_id):
    """Purchases whose renamed display names wait to be submitted go with this version."""
    for group, _ in pages(f"/v1/apps/{app_id}/subscriptionGroups?limit=10"):
        for sub, _ in pages(f"/v1/subscriptionGroups/{group['id']}/subscriptions?limit=50"):
            state = sub["attributes"].get("state")
            print(f"subscription {sub['attributes'].get('productId')} state={state}")
            if state == "READY_TO_SUBMIT":
                status, payload = call("POST", "/v1/subscriptionSubmissions", {
                    "data": {"type": "subscriptionSubmissions",
                             "relationships": {"subscription": {"data": {"type": "subscriptions", "id": sub["id"]}}}}})
                show(f"submit subscription {sub['attributes'].get('productId')}", status, payload)
    for iap, _ in pages(f"/v1/apps/{app_id}/inAppPurchasesV2?limit=50"):
        if iap["attributes"].get("productId") != LIFETIME["productId"]:
            continue
        state = iap["attributes"].get("state")
        print(f"in-app purchase {LIFETIME['productId']} state={state}")
        if state == "READY_TO_SUBMIT":
            status, payload = call("POST", "/v1/inAppPurchaseSubmissions", {
                "data": {"type": "inAppPurchaseSubmissions",
                         "relationships": {"inAppPurchaseV2": {"data": {"type": "inAppPurchases", "id": iap["id"]}}}}})
            show(f"submit in-app purchase {LIFETIME['productId']}", status, payload)


def open_submission(app_id):
    for item, _ in pages(f"/v1/reviewSubmissions?filter[app]={app_id}&filter[platform]=IOS&limit=20"):
        if item["attributes"].get("state") == "READY_FOR_REVIEW":
            print(f"draft review submission {item['id']}")
            return item["id"]
    status, payload = call("POST", "/v1/reviewSubmissions", {
        "data": {"type": "reviewSubmissions", "attributes": {"platform": "IOS"},
                 "relationships": {"app": {"data": {"type": "apps", "id": app_id}}}}})
    return payload["data"]["id"] if show("create review submission", status, payload) else None


def main():
    missing = [n for n in ("ASC_KEY_ID", "ASC_ISSUER_ID", "ASC_KEY_PATH") if not os.environ.get(n)]
    if missing:
        print("missing " + ", ".join(missing))
        return 1
    app_id = find_app()
    if app_id is None:
        print("no app record")
        return 1
    version_id, state, release = the_version(app_id)
    print(f"version {VERSION}: id={version_id} state={state} release={release}")
    if version_id is None or state not in EDITABLE:
        print("nothing to submit: run the metadata task first, or the version is already in review")
        return 1
    if release != "MANUAL":
        status, payload = call("PATCH", f"/v1/appStoreVersions/{version_id}", {
            "data": {"type": "appStoreVersions", "id": version_id, "attributes": {"releaseType": "MANUAL"}}})
        if not show("release type manual", status, payload):
            return 1
    build_id = newest_build(app_id)
    if build_id is None:
        return 1
    status, payload = call("PATCH", f"/v1/appStoreVersions/{version_id}/relationships/build",
                           {"data": {"type": "builds", "id": build_id}})
    if not show("attach build", status, payload):
        return 1
    submit_ready_purchases(app_id)
    submission_id = open_submission(app_id)
    if submission_id is None:
        return 1
    status, payload = call("POST", "/v1/reviewSubmissionItems", {
        "data": {"type": "reviewSubmissionItems",
                 "relationships": {
                     "reviewSubmission": {"data": {"type": "reviewSubmissions", "id": submission_id}},
                     "appStoreVersion": {"data": {"type": "appStoreVersions", "id": version_id}}}}})
    show("add version to submission", status, payload, ok=(200, 201, 409))
    status, payload = call("PATCH", f"/v1/reviewSubmissions/{submission_id}", {
        "data": {"type": "reviewSubmissions", "id": submission_id, "attributes": {"submitted": True}}})
    if not show("submit for review", status, payload):
        return 1
    _, state, release = the_version(app_id)
    print(f"version {VERSION} now: state={state} release={release}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
