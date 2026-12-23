"""Diagnostic et essai des alertes e-mail de l'administrateur.

1) Affiche les dates des derniers e-mails demandés (private.mail_log) et les codes de réponse de
   l'Edge Function admin-mail (net._http_response), sans nom ni message : le journal est public.
2) Si MAIL_TEST=true : crée un vrai message « Une idée, un souci ? » et une vraie alerte de blocage
   (marqués ESSAI), ce qui déclenche les deux e-mails, puis les efface.
"""

import json
import os
import time
import urllib.error
import urllib.request


def query(sql):
    ref = os.environ["SUPABASE_PROJECT_REF"]
    req = urllib.request.Request(
        f"https://api.supabase.com/v1/projects/{ref}/database/query",
        data=json.dumps({"query": sql}).encode(),
        headers={"Authorization": "Bearer " + os.environ["SUPABASE_ACCESS_TOKEN"],
                 "Content-Type": "application/json"},
        method="POST",
    )
    try:
        with urllib.request.urlopen(req, timeout=60) as resp:
            return json.loads(resp.read().decode() or "null")
    except urllib.error.HTTPError as e:
        return {"erreur": e.code}


def show(title, sql):
    print("==", title)
    rows = query(sql)
    print(json.dumps(rows, ensure_ascii=False, indent=1, default=str)[:4000])


# Le dépôt est public, donc ce journal aussi : jamais de nom, de sujet ni de message ici,
# seulement des nombres, des dates et des codes de réponse.
def diagnostic():
    show("Réglage mail_hook_secret présent ?", "select count(*) as present from private.settings where key = 'mail_hook_secret';")
    show("Déclencheurs e-mail", "select tgname, tgrelid::regclass::text as tbl, tgenabled from pg_trigger where tgname like '%_mail';")
    show("Derniers e-mails demandés", "select at from private.mail_log order by at desc limit 10;")
    show("E-mails en attente", "select count(*) as en_attente from private.mail_queue;")
    show("Réponses HTTP récentes (pg_net)",
         "select id, status_code, substring(content from '\\m[45][0-9][0-9]\\M') as code_gmail, "
         "timed_out, created from net._http_response order by created desc limit 15;")
    show("Derniers feedback", "select id, user_id is not null as compte, created_at from public.feedback order by created_at desc limit 5;")


def main():
    diagnostic()
    if os.environ.get("MAIL_TEST") != "true":
        return
    print("\n##### ESSAI : un message d'aide et une alerte de blocage")
    show("Message d'aide (essai)", (
        "insert into public.feedback (user_id, message, app_version, device) values (null, "
        "'ESSAI : ceci est un faux message « Une idée, un souci ? » envoyé pour tester les alertes e-mail.', "
        "'essai', 'GitHub Actions') returning id;"))
    show("Alerte de blocage (essai)", (
        "insert into public.security_alerts (user_id, action, hits) values (null, 'ESSAI blocage', 99) returning id;"))
    time.sleep(20)
    diagnostic()
    show("Nettoyage", (
        "delete from public.feedback where app_version = 'essai' and device = 'GitHub Actions'; "
        "delete from public.security_alerts where action = 'ESSAI blocage'; select 'ok' as fait;"))


if __name__ == "__main__":
    main()
