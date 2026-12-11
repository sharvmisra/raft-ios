"""Exercise three independent users over HTTP against the loopback development server."""
import concurrent.futures
import datetime
import json
import urllib.request
import urllib.error
import uuid

BASE = "http://127.0.0.1:55431"


def request(path, body, token="", expected=200):
    req = urllib.request.Request(
        BASE + path,
        json.dumps(body).encode(),
        {"Content-Type": "application/json", "Authorization": "Bearer " + token},
    )
    try:
        res = urllib.request.urlopen(req, timeout=12)
    except urllib.error.HTTPError as error:
        res = error
    data = json.loads(res.read())
    assert res.status == expected, (path, res.status, data)
    return data


def new_user(name):
    session = request("/dev/signin", {})
    token = session["access_token"]
    pair(token, "profile", {"name": name, "zone": "America/New_York"})
    return token


def pair(token, cmd, args=None, expected=200):
    return request(
        "/functions/v1/pair", {"command": cmd, "args": args or {}}, token, expected
    )


def dedicated(token, cmd, args=None, expected=200):
    return request("/functions/v1/" + cmd, args or {}, token, expected)


def jpeg():
    # A real 2 × 2 JPEG fixture keeps the HTTP test dependency-free.
    return "/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDAAgGBgcGBQgHBwcJCQgKDBQNDAsLDBkSEw8UHRofHh0aHBwgJC4nICIsIxwcKDcpLDAxNDQ0Hyc5PTgyPC4zNDL/2wBDAQgJCQwLDBgNDRgyIRwhMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjL/wAARCAACAAIDASIAAhEBAxEB/8QAFQABAQAAAAAAAAAAAAAAAAAAAAP/xAAUEAEAAAAAAAAAAAAAAAAAAAAA/8QAFQEBAQAAAAAAAAAAAAAAAAAAAgX/xAAUEQEAAAAAAAAAAAAAAAAAAAAA/9oADAMBAAIRAxEAPwCgApD/2Q=="


def main():
    a, b, c = [new_user(n) for n in ("Aster", "Brook", "Cedar")]
    p = pair(
        a,
        "create",
        {"name": "Pip", "rock": 1, "goal": 2, "zone": "America/New_York", "dow": 1},
    )["pair"]
    code = dedicated(a, "create-invite")["code"]
    assert dedicated("", "invite-preview", {"code": code})["pet"] == "Pip"
    joined = dedicated(b, "accept-invite", {"code": code, "goal": 3})["pair"]
    assert len(joined["members"]) == 2 and not joined["paid"]
    args = {
        "id": str(uuid.uuid4()),
        "pairID": p["id"],
        "jpeg": jpeg(),
        "caption": "Morning swim",
        "zone": "America/New_York",
        "capturedAt": datetime.datetime.now(datetime.timezone.utc).isoformat(),
        "catchup": False,
    }
    dedicated(a, "submit-checkin", args, 402)
    request("/dev/trial", {}, a)
    request("/dev/uploads", {"online": False}, a)
    try:
        dedicated(a, "submit-checkin", args, 503)
    finally:
        request("/dev/uploads", {"online": True}, a)
    assert pair(a, "state")["pair"]["fish"] == 0
    with concurrent.futures.ThreadPoolExecutor(max_workers=3) as pool:
        results = list(
            pool.map(lambda _: dedicated(a, "submit-checkin", args), range(3))
        )
    assert all(r["receipt"]["counted"] for r in results)
    assert pair(b, "state")["pair"]["fish"] == 1
    extra = dedicated(a, "submit-checkin", {**args, "id": str(uuid.uuid4())})
    assert not extra["receipt"]["counted"]
    bshot = dedicated(
        b,
        "submit-checkin",
        {
            **args,
            "id": str(uuid.uuid4()),
            "capturedAt": datetime.datetime.now(datetime.timezone.utc).isoformat(),
        },
    )
    assert bshot["pair"]["fish"] == 2
    url = pair(b, "photo", {"id": args["id"]})["url"]
    assert urllib.request.urlopen(url).read()[:3] == bytes([255, 216, 255])
    pair(c, "photo", {"id": args["id"]}, 422)
    pair(b, "react", {"id": args["id"], "emoji": "👏", "comment": "We did it"})
    assert (
        next(x for x in pair(a, "state")["pair"]["photos"] if x["id"] == args["id"])[
            "comment"
        ]
        == "We did it"
    )
    dedicated(b, "nudge")
    dedicated(b, "nudge", expected=422)
    pause = dedicated(a, "request-pause", {"duration": 1})["pair"]["pause"]
    assert pair(b, "respond-pause", {"id": pause["id"], "accept": True})["pair"][
        "pause"
    ]["approved"]
    pair(b, "report", {"id": args["id"]})
    pair(a, "delete-photo", {"id": args["id"]})
    assert pair(b, "state")["pair"]["fish"] == 2
    pair(b, "photo", {"id": args["id"]}, 422)
    kept = next(x for x in pair(b, "state")["pair"]["photos"] if not x["counted"])
    previous_link = pair(b, "photo", {"id": kept["id"]})["url"]
    pair(b, "unpair")
    try:
        urllib.request.urlopen(previous_link)
    except urllib.error.HTTPError as e:
        assert e.code in (403, 404)
    else:
        raise AssertionError("An old partner URL still opens after unpairing")
    archive = pair(a, "state")
    assert archive.get("pair") is None and len(archive["archive"]) == 1
    pair(b, "photo", {"id": archive["archive"][0]["id"]}, 422)
    for t in (a, b, c):
        pair(t, "delete-account")
    print(
        "PASS — pairing, private JPEG storage, subscription gate, parallel retries, counts, reaction, nudge, pause, report, delete, archive, unpair, account deletion."
    )


if __name__ == "__main__":
    main()
