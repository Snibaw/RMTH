"""Vide puis supprime un bucket du stockage Supabase (sans effet s'il n'existe plus).

  python3 remove_bucket.py sounds

Variables : SUPABASE_ACCESS_TOKEN, SUPABASE_PROJECT_REF. La clé de service est lue à la volée
par l'API de gestion : elle n'est ni stockée ni affichée.
"""

import json
import os
import sys
import urllib.error
import urllib.request

REF = os.environ["SUPABASE_PROJECT_REF"]
TOKEN = os.environ["SUPABASE_ACCESS_TOKEN"]
BASE = f"https://{REF}.supabase.co"


def service_key():
    req = urllib.request.Request(
        f"https://api.supabase.com/v1/projects/{REF}/api-keys?reveal=true",
        headers={"Authorization": "Bearer " + TOKEN},
    )
    with urllib.request.urlopen(req, timeout=60) as resp:
        for key in json.load(resp):
            if key.get("name") == "service_role" and key.get("api_key"):
                return key["api_key"]
    sys.exit("Clé de service introuvable.")


def storage(key, path, method):
    req = urllib.request.Request(
        f"{BASE}/storage/v1/{path}",
        data=b"{}",
        headers={"Authorization": "Bearer " + key, "apikey": key, "Content-Type": "application/json"},
        method=method,
    )
    with urllib.request.urlopen(req, timeout=120) as resp:
        return resp.status


def main(bucket):
    key = service_key()
    try:
        storage(key, f"bucket/{bucket}/empty", "POST")
        storage(key, f"bucket/{bucket}", "DELETE")
        print("Bucket supprimé :", bucket)
    except urllib.error.HTTPError as e:
        body = e.read().decode(errors="replace")
        if e.code == 404 or "not found" in body.lower():
            print("Bucket déjà absent :", bucket)
        else:
            print("Refus de Supabase :", e.code, body)
            sys.exit(1)


if __name__ == "__main__":
    main(sys.argv[1])
