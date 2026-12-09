"""Vide puis supprime un bucket du stockage Supabase (sans effet s'il n'existe plus).

  python3 remove_bucket.py sounds

Variables : SUPABASE_ACCESS_TOKEN, SUPABASE_PROJECT_REF. La clé de service est lue à la volée
par l'API de gestion : elle n'est ni stockée ni affichée.
"""

import json
import os
import sys
import time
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


def storage(key, path, method, body=None):
    req = urllib.request.Request(
        f"{BASE}/storage/v1/{path}",
        data=json.dumps(body or {}).encode(),
        headers={"Authorization": "Bearer " + key, "apikey": key, "Content-Type": "application/json"},
        method=method,
    )
    with urllib.request.urlopen(req, timeout=120) as resp:
        return json.load(resp)


def files(key, bucket, prefix=""):
    """Tous les fichiers du bucket (les dossiers sont parcourus)."""
    found = []
    for item in storage(key, f"object/list/{bucket}", "POST", {"prefix": prefix, "limit": 1000}):
        path = f"{prefix}/{item['name']}" if prefix else item["name"]
        if item.get("id"):
            found.append(path)
        else:
            found += files(key, bucket, path)
    return found


def main(bucket):
    key = service_key()
    try:
        paths = files(key, bucket)
        for i in range(0, len(paths), 100):
            storage(key, f"object/{bucket}", "DELETE", {"prefixes": paths[i:i + 100]})
        print("Fichiers effacés :", len(paths))
        for attempt in range(5):
            try:
                storage(key, f"bucket/{bucket}", "DELETE")
                break
            except urllib.error.HTTPError as e:
                body = e.read().decode(errors="replace")
                if "NoSuchBucket" in body or "not found" in body.lower():
                    print("Bucket déjà absent :", bucket)
                    return
                if "ResourceNotEmpty" not in body or attempt == 4:
                    sys.exit(f"Refus de Supabase : {e.code} {body}")
                time.sleep(5)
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
