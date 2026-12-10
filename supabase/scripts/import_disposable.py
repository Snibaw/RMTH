"""Met à jour la liste des domaines d'adresses e-mail jetables (table public.disposable_domains).

Source : https://github.com/disposable-email-domains/disposable-email-domains (domaine public).
Variables : SUPABASE_ACCESS_TOKEN, SUPABASE_PROJECT_REF.
"""

import json
import os
import re
import sys
import urllib.error
import urllib.request

SOURCE = (
    "https://raw.githubusercontent.com/disposable-email-domains/disposable-email-domains/"
    "main/disposable_email_blocklist.conf"
)
# Domaines courants à ne jamais bloquer, même si la liste se trompe un jour.
NEVER = {"gmail.com", "googlemail.com", "outlook.com", "outlook.fr", "hotmail.com", "hotmail.fr",
         "live.com", "live.fr", "yahoo.com", "yahoo.fr", "icloud.com", "me.com", "orange.fr",
         "wanadoo.fr", "free.fr", "sfr.fr", "laposte.net", "bbox.fr", "proton.me", "protonmail.com"}


def main():
    with urllib.request.urlopen(SOURCE, timeout=60) as resp:
        lines = resp.read().decode().splitlines()
    domains = sorted({l.strip().lower() for l in lines
                      if re.fullmatch(r"[a-z0-9.-]+\.[a-z]{2,}", l.strip().lower())} - NEVER)
    if len(domains) < 1000:
        print("Liste trop courte, rien changé :", len(domains))
        sys.exit(1)
    values = ",".join("('" + d + "')" for d in domains)
    sql = f"insert into public.disposable_domains (domain) values {values} on conflict do nothing;"
    ref = os.environ["SUPABASE_PROJECT_REF"]
    req = urllib.request.Request(
        f"https://api.supabase.com/v1/projects/{ref}/database/query",
        data=json.dumps({"query": sql}).encode(),
        headers={"Authorization": "Bearer " + os.environ["SUPABASE_ACCESS_TOKEN"],
                 "Content-Type": "application/json"},
        method="POST",
    )
    try:
        with urllib.request.urlopen(req, timeout=120) as resp:
            print(f"{len(domains)} domaines jetables à jour.", resp.status)
    except urllib.error.HTTPError as e:
        print("Refus de l'API Supabase :", e.code, e.read().decode(errors="replace"))
        sys.exit(1)


if __name__ == "__main__":
    main()
