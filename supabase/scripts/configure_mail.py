"""Alertes de l'administrateur par e-mail : donne l'accès Gmail à Supabase.

Variables : SUPABASE_ACCESS_TOKEN, SUPABASE_PROJECT_REF,
GMAIL_SMTP_USER (adresse Gmail de l'app, qui envoie), GMAIL_APP_PASSWORD (mot de passe
d'application Google de cette adresse). Les alertes sont envoyées à cette même adresse
(choix de Snibaw : snibawdev@gmail.com, pas le compte Google administrateur).

- secrets de l'Edge Function admin-mail ;
- MAIL_HOOK_SECRET aussi dans private.settings, pour que la base puisse appeler la fonction.
Écrit « configured=true » dans $GITHUB_OUTPUT quand tout est en place, et « first=true »
la première fois (ou quand le mot de passe change) pour envoyer un e-mail d'essai.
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
            return json.loads(resp.read().decode() or "null")
    except urllib.error.HTTPError as e:
        print("Refus de l'API Supabase :", path, e.code, e.read().decode(errors="replace"))
        sys.exit(1)


def output(**values):
    path = os.environ.get("GITHUB_OUTPUT")
    if path:
        with open(path, "a", encoding="utf-8") as f:
            for k, v in values.items():
                f.write(f"{k}={v}\n")


def main():
    user = os.environ.get("GMAIL_SMTP_USER", "").strip()
    password = os.environ.get("GMAIL_APP_PASSWORD", "").replace(" ", "").strip()
    if not user or not password:
        print("GMAIL_SMTP_USER ou GMAIL_APP_PASSWORD absent : alertes par e-mail non activées.")
        output(configured="false", first="false")
        return
    to = user
    secret = hashlib.sha256(("rmth-mail:" + user + ":" + password + ":" + to).encode()).hexdigest()
    rows = call("database/query", {"query": "select value from private.settings where key = 'mail_hook_secret';"})
    first = not rows or rows[0].get("value") != secret
    call("secrets", [
        {"name": "GMAIL_SMTP_USER", "value": user},
        {"name": "GMAIL_APP_PASSWORD", "value": password},
        {"name": "ADMIN_ALERT_TO", "value": to},
        {"name": "MAIL_HOOK_SECRET", "value": secret},
    ])
    call("database/query", {"query": (
        "insert into private.settings (key, value) values ('mail_hook_secret', '" + secret + "') "
        "on conflict (key) do update set value = excluded.value;"
    )})
    print("Alertes par e-mail configurées.")
    output(configured="true", first="true" if first else "false")


if __name__ == "__main__":
    main()
