"""Désigne l'administrateur de l'app (page « Signalements » dans Réglages).

Variables : SUPABASE_ACCESS_TOKEN, SUPABASE_PROJECT_REF, ADMIN_EMAIL (secret GitHub).
Le compte doit déjà exister (première connexion Google faite).
"""

import json
import os
import sys
import urllib.error
import urllib.request


def main():
    email = os.environ.get("ADMIN_EMAIL", "").strip().lower()
    if not email:
        print("ADMIN_EMAIL absent : aucun administrateur désigné.")
        return
    ref = os.environ["SUPABASE_PROJECT_REF"]
    quoted = email.replace("'", "''")
    query = (
        "insert into public.app_admins (user_id) "
        f"select id from auth.users where lower(email) = '{quoted}' on conflict do nothing "
        "returning user_id;"
    )
    req = urllib.request.Request(
        f"https://api.supabase.com/v1/projects/{ref}/database/query",
        data=json.dumps({"query": query}).encode(),
        headers={
            "Authorization": "Bearer " + os.environ["SUPABASE_ACCESS_TOKEN"],
            "Content-Type": "application/json",
        },
        method="POST",
    )
    try:
        with urllib.request.urlopen(req, timeout=60) as resp:
            print("Administrateur à jour.", resp.status)
    except urllib.error.HTTPError as e:
        print("Refus de l'API Supabase :", e.code, e.read().decode(errors="replace"))
        sys.exit(1)


if __name__ == "__main__":
    main()
