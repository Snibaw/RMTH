"""Notifications instantanées : donne le compte de service Firebase à Supabase.

Variables : SUPABASE_ACCESS_TOKEN, SUPABASE_PROJECT_REF, FIREBASE_SERVICE_ACCOUNT (secret GitHub,
le fichier JSON du compte de service Firebase, collé tel quel).

- secrets de l'Edge Function push : FIREBASE_SERVICE_ACCOUNT et PUSH_HOOK_SECRET ;
- PUSH_HOOK_SECRET aussi dans private.settings, pour que la base puisse appeler la fonction.
Le secret partagé est dérivé du compte de service : il ne change que si celui-ci change.
Écrit « configured=true » dans $GITHUB_OUTPUT quand tout est en place.
"""

import hashlib
import json
import os
import sys
import urllib.error
import urllib.request


def call(path, payload):
    ref = os.environ["SUPABASE_PROJECT_REF"]
    req = urllib.request.Request(
        f"https://api.supabase.com/v1/projects/{ref}/{path}",
        data=json.dumps(payload).encode(),
        headers={
            "Authorization": "Bearer " + os.environ["SUPABASE_ACCESS_TOKEN"],
            "Content-Type": "application/json",
        },
        method="POST",
    )
    try:
        with urllib.request.urlopen(req, timeout=60) as resp:
            return resp.status
    except urllib.error.HTTPError as e:
        print("Refus de l'API Supabase :", path, e.code, e.read().decode(errors="replace"))
        sys.exit(1)


def output(value):
    path = os.environ.get("GITHUB_OUTPUT")
    if path:
        with open(path, "a", encoding="utf-8") as f:
            f.write(f"configured={value}\n")


def main():
    raw = os.environ.get("FIREBASE_SERVICE_ACCOUNT", "").strip()
    if not raw:
        print("FIREBASE_SERVICE_ACCOUNT absent : notifications instantanées non activées.")
        output("false")
        return
    try:
        account = json.loads(raw)
        for key in ("project_id", "client_email", "private_key"):
            if not account.get(key):
                raise ValueError(key)
    except (ValueError, json.JSONDecodeError) as e:
        print("FIREBASE_SERVICE_ACCOUNT n'est pas le fichier JSON du compte de service :", e)
        sys.exit(1)
    compact = json.dumps(account, separators=(",", ":"))
    secret = hashlib.sha256(("rmth-push:" + compact).encode()).hexdigest()
    call("secrets", [
        {"name": "FIREBASE_SERVICE_ACCOUNT", "value": compact},
        {"name": "PUSH_HOOK_SECRET", "value": secret},
    ])
    call("database/query", {"query": (
        "insert into private.settings (key, value) values ('push_hook_secret', '" + secret + "') "
        "on conflict (key) do update set value = excluded.value;"
    )})
    print("Notifications instantanées configurées (projet Firebase " + account["project_id"] + ").")
    output("true")


if __name__ == "__main__":
    main()
