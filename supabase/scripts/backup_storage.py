"""Copie tous les fichiers Storage du projet (photos, voix...) dans un dossier local.

Utilisé par l'Action « Supabase - sauvegarde hebdomadaire ». La clé service_role est lue
par l'API de gestion avec SUPABASE_ACCESS_TOKEN : elle n'est jamais écrite nulle part.

Variables : SUPABASE_ACCESS_TOKEN, SUPABASE_PROJECT_REF. Argument : dossier de destination.
"""

import json
import os
import sys
import urllib.parse
import urllib.request

REF = os.environ["SUPABASE_PROJECT_REF"]
API = f"https://{REF}.supabase.co/storage/v1"


def call(url, headers, data=None, raw=False):
    req = urllib.request.Request(url, data=data, headers=headers)
    with urllib.request.urlopen(req, timeout=120) as resp:
        body = resp.read()
    return body if raw else json.loads(body)


def service_key():
    keys = call(
        f"https://api.supabase.com/v1/projects/{REF}/api-keys?reveal=true",
        {"Authorization": f"Bearer {os.environ['SUPABASE_ACCESS_TOKEN']}"},
    )
    for k in keys:
        if k.get("name") == "service_role" and k.get("api_key"):
            return k["api_key"]
    for k in keys:  # nouvelles clés « secret »
        if k.get("type") == "secret" and k.get("api_key"):
            return k["api_key"]
    sys.exit("Clé service_role introuvable")


def main():
    dest = sys.argv[1]
    key = service_key()
    auth = {"Authorization": f"Bearer {key}", "apikey": key}
    count = size = 0
    for bucket in call(f"{API}/bucket", auth):
        todo = [""]
        while todo:
            prefix = todo.pop()
            offset = 0
            while True:
                body = json.dumps({"prefix": prefix, "limit": 1000, "offset": offset}).encode()
                items = call(
                    f"{API}/object/list/{bucket['id']}",
                    {**auth, "Content-Type": "application/json"},
                    body,
                )
                for item in items:
                    path = f"{prefix}{item['name']}"
                    if item.get("id") is None:  # dossier
                        todo.append(path + "/")
                        continue
                    quoted = urllib.parse.quote(path)
                    data = call(f"{API}/object/{bucket['id']}/{quoted}", auth, raw=True)
                    target = os.path.join(dest, bucket["id"], path)
                    os.makedirs(os.path.dirname(target), exist_ok=True)
                    with open(target, "wb") as f:
                        f.write(data)
                    count += 1
                    size += len(data)
                if len(items) < 1000:
                    break
                offset += 1000
    print(f"{count} fichiers Storage copiés ({size / 1e6:.1f} Mo)")


if __name__ == "__main__":
    main()
