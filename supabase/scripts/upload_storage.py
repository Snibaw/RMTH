"""Dépose des fichiers dans le stockage Supabase depuis une GitHub Action.

  python3 upload_storage.py release <apk> <build> <version>
      APK de la mise à jour proposée dans l'app : bucket public « releases », puis
      app_config.latest_app = {"build", "version", "url"}.
  python3 upload_storage.py sounds <dossier>
      Sons du banc d'essai : chaque <dossier>/<emplacement>/<fichier> absent du bucket
      « sounds » y est déposé (les fichiers déjà là ne sont jamais remplacés).

Variables : SUPABASE_ACCESS_TOKEN, SUPABASE_PROJECT_REF. La clé de service est lue à la volée
par l'API de gestion : elle n'est ni stockée ni affichée.
"""

import json
import mimetypes
import os
import sys
import urllib.error
import urllib.parse
import urllib.request

REF = os.environ["SUPABASE_PROJECT_REF"]
TOKEN = os.environ["SUPABASE_ACCESS_TOKEN"]
BASE = f"https://{REF}.supabase.co"
LIMIT = 50 * 1024 * 1024  # limite par fichier de l'offre gratuite


def management(path, body=None, method="GET"):
    req = urllib.request.Request(
        f"https://api.supabase.com/v1/projects/{REF}/{path}",
        data=None if body is None else json.dumps(body).encode(),
        headers={"Authorization": "Bearer " + TOKEN, "Content-Type": "application/json"},
        method=method,
    )
    with urllib.request.urlopen(req, timeout=60) as resp:
        return json.load(resp)


def service_key():
    for key in management("api-keys?reveal=true"):
        if key.get("name") == "service_role" and key.get("api_key"):
            return key["api_key"]
    sys.exit("Clé de service introuvable.")


def upload(key, bucket, path, data, content_type, upsert):
    req = urllib.request.Request(
        f"{BASE}/storage/v1/object/{bucket}/{urllib.parse.quote(path)}",
        data=data,
        headers={
            "Authorization": "Bearer " + key,
            "apikey": key,
            "Content-Type": content_type,
            "x-upsert": "true" if upsert else "false",
            "cache-control": "max-age=60",
        },
        method="POST",
    )
    with urllib.request.urlopen(req, timeout=600) as resp:
        return resp.status


def existing(key, bucket, folder):
    req = urllib.request.Request(
        f"{BASE}/storage/v1/object/list/{bucket}",
        data=json.dumps({"prefix": folder, "limit": 1000}).encode(),
        headers={"Authorization": "Bearer " + key, "apikey": key, "Content-Type": "application/json"},
        method="POST",
    )
    with urllib.request.urlopen(req, timeout=60) as resp:
        return {item["name"] for item in json.load(resp)}


def release(apk, build, version):
    size = os.path.getsize(apk)
    if size > LIMIT:
        print(f"::warning::APK de {size // 1048576} Mo, au-delà de la limite de 50 Mo : mise à jour dans l'app non publiée.")
        return
    key = service_key()
    with open(apk, "rb") as f:
        upload(key, "releases", "raconte-moi-ton-histoire.apk", f.read(), "application/vnd.android.package-archive", True)
    url = f"{BASE}/storage/v1/object/public/releases/raconte-moi-ton-histoire.apk?build={int(build)}"
    value = json.dumps({"build": int(build), "version": version, "url": url}).replace("'", "''")
    management(
        "database/query",
        {"query": f"insert into public.app_config (key, value, updated_at) values ('latest_app', '{value}'::jsonb, now()) "
                  "on conflict (key) do update set value = excluded.value, updated_at = now();"},
        "POST",
    )
    print(f"APK déposé ({size // 1048576} Mo), build {build}.")


def sounds(folder):
    key = service_key()
    for slot in sorted(os.listdir(folder)):
        slot_dir = os.path.join(folder, slot)
        if not os.path.isdir(slot_dir):
            continue
        already = existing(key, "sounds", slot)
        for name in sorted(os.listdir(slot_dir)):
            if name in already:
                continue
            content_type = mimetypes.guess_type(name)[0] or "audio/wav"
            with open(os.path.join(slot_dir, name), "rb") as f:
                upload(key, "sounds", f"{slot}/{name}", f.read(), content_type, False)
            print("Son déposé :", f"{slot}/{name}")


if __name__ == "__main__":
    try:
        if sys.argv[1] == "release":
            release(sys.argv[2], sys.argv[3], sys.argv[4])
        elif sys.argv[1] == "sounds":
            sounds(sys.argv[2])
        else:
            sys.exit("Commande inconnue.")
    except urllib.error.HTTPError as e:
        print("Refus de Supabase :", e.code, e.read().decode(errors="replace"))
        sys.exit(1)
