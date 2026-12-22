"""Désigne l'administrateur de l'app (tableau de bord https://dash.snibaw.pages.dev).

Variables : SUPABASE_ACCESS_TOKEN, SUPABASE_PROJECT_REF, ADMIN_EMAIL (secret GitHub, une ou plusieurs
adresses séparées par des virgules) et GMAIL_SMTP_USER (la boîte des alertes, aussi administrateur).
Les adresses sont gardées dans app_admin_emails : tout compte ouvert avec l'une d'elles (Google ou
e-mail), même après ce déploiement, est administrateur. Les comptes existants sont aussi ajoutés
à app_admins (notifications de l'administrateur, limites relevées).
"""
import json
import os
import sys
import urllib.error
import urllib.request


def main():
    raw = os.environ.get("ADMIN_EMAIL", "") + "," + os.environ.get("GMAIL_SMTP_USER", "")
    emails = sorted({e.strip().lower() for e in raw.split(",") if "@" in e})
    if not emails:
        print("ADMIN_EMAIL absent : aucun administrateur désigné.")
        return
    ref = os.environ["SUPABASE_PROJECT_REF"]
    values = ", ".join("('" + e.replace("'", "''") + "')" for e in emails)
    query = (
        f"insert into public.app_admin_emails (email) values {values} on conflict do nothing; "
        "insert into public.app_admins (user_id) "
        "select u.id from auth.users u join public.app_admin_emails e on e.email = lower(u.email) "
        "on conflict do nothing;"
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
            print(f"Administrateur à jour ({len(emails)} adresse(s)).", resp.status)
    except urllib.error.HTTPError as e:
        print("Refus de l'API Supabase :", e.code, e.read().decode(errors="replace"))
        sys.exit(1)


if __name__ == "__main__":
    main()
