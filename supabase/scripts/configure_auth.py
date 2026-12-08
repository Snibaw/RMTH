"""Réglages d'authentification du projet Supabase, appliqués par l'API de gestion.

- connexion Google uniquement (connexion anonyme désactivée) ;
- e-mails « lien magique » et « changement d'adresse » qui donnent un code à saisir dans l'app
  (l'app n'ouvre pas de lien) : utilisés par « Retrouver mon livre » et « Sauvegarder mon livre ».

Variables : SUPABASE_ACCESS_TOKEN, SUPABASE_PROJECT_REF, et facultatives GOOGLE_WEB_CLIENT_ID,
GOOGLE_WEB_CLIENT_SECRET (connexion Google).
"""

import json
import os
import sys
import urllib.error
import urllib.request

TEMPLATE = """<div style="font-family: Georgia, serif; color: #3b2a1f; max-width: 480px">
  <h2 style="font-weight: normal">Raconte Moi Ton Histoire</h2>
  <p>{intro}</p>
  <p style="font-size: 32px; letter-spacing: 6px; font-weight: bold">{{{{ .Token }}}}</p>
  <p style="color: #8a7a6a; font-size: 13px">Ce code est valable une heure. Si tu n'as rien demandé, ignore ce message.</p>
</div>"""

# Décision 2026-12-06 : connexion Google uniquement, plus de livres invités (anonymes).
# Les livres gérés (proches sans téléphone) sont créés en SQL et ne dépendent pas de ce réglage.
BASE = {
    "external_anonymous_users_enabled": False,
    # Google uniquement : pas d'inscription par e-mail / mot de passe ni par téléphone.
    "external_email_enabled": False,
    "external_phone_enabled": False,
    "security_manual_linking_enabled": False,
}

# Connexion Google : activée dès que les secrets GOOGLE_WEB_CLIENT_ID et GOOGLE_WEB_CLIENT_SECRET
# existent dans GitHub. L'app envoie un jeton Google natif, d'où le saut de la vérification du nonce.
if os.environ.get("GOOGLE_WEB_CLIENT_ID") and os.environ.get("GOOGLE_WEB_CLIENT_SECRET"):
    BASE.update(
        {
            "external_google_enabled": True,
            "external_google_client_id": os.environ["GOOGLE_WEB_CLIENT_ID"],
            "external_google_secret": os.environ["GOOGLE_WEB_CLIENT_SECRET"],
            "external_google_skip_nonce_check": True,
        }
    )

# Modèles d'e-mail : refusés par Supabase tant que le projet gratuit utilise l'envoi intégré.
# Ils s'appliqueront une fois un SMTP personnalisé configuré (Authentication › Emails › SMTP).
TEMPLATES = {
    "mailer_subjects_magic_link": "Ton code pour retrouver ton livre",
    "mailer_templates_magic_link_content": TEMPLATE.format(
        intro="Voici le code à saisir dans l'app pour retrouver ton livre :"
    ),
    "mailer_subjects_email_change": "Ton code pour sauvegarder ton livre",
    "mailer_templates_email_change_content": TEMPLATE.format(
        intro="Voici le code à saisir dans l'app pour relier cette adresse à ton livre :"
    ),
}


def patch(config):
    ref = os.environ["SUPABASE_PROJECT_REF"]
    req = urllib.request.Request(
        f"https://api.supabase.com/v1/projects/{ref}/config/auth",
        data=json.dumps(config).encode(),
        headers={
            "Authorization": "Bearer " + os.environ["SUPABASE_ACCESS_TOKEN"],
            "Content-Type": "application/json",
        },
        method="PATCH",
    )
    try:
        with urllib.request.urlopen(req, timeout=60) as resp:
            return resp.status, ""
    except urllib.error.HTTPError as e:
        return e.code, e.read().decode(errors="replace")


def main():
    status, body = patch({**BASE, **TEMPLATES})
    if status < 300:
        print("Réglages d'authentification et modèles d'e-mail appliqués.")
        return
    if "entitlement_required" in body:
        print("Modèles d'e-mail non appliqués : il faut d'abord un SMTP personnalisé.")
        status, body = patch(BASE)
        if status < 300:
            print("Connexion anonyme désactivée" + (", Google activé." if "external_google_enabled" in BASE else "."))
            return
    print("Refus de l'API Supabase :", status, body)
    sys.exit(1)


if __name__ == "__main__":
    main()
