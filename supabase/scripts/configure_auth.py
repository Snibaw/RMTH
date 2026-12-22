"""Réglages d'authentification du projet Supabase, appliqués par l'API de gestion.

Décision 2026-12-10 : trois façons d'ouvrir son livre.
- Google (option principale) ;
- e-mail + mot de passe, confirmé par un code à 6 chiffres envoyé par mail (l'app n'ouvre aucun
  lien, ça marche pareil sur Android et sur le site). Envoi par le Gmail de Snibaw (SMTP) ;
- mode démo (compte anonyme) : on écrit son livre, sans aucun échange (verrou dans la base, voir
  la migration 20261210150000). Un compte démo devient un vrai compte sans rien perdre.
- captcha Cloudflare Turnstile sur l'inscription, la démo et le mot de passe, dès que les secrets
  TURNSTILE_* existent ; la clé de site (publique) est écrite dans app_config pour l'app.

Variables : SUPABASE_ACCESS_TOKEN, SUPABASE_PROJECT_REF, et facultatives GOOGLE_WEB_CLIENT_ID,
GOOGLE_WEB_CLIENT_SECRET (Google), GMAIL_SMTP_USER, GMAIL_APP_PASSWORD (envoi des codes),
TURNSTILE_SITE_KEY, TURNSTILE_SECRET_KEY (captcha).
"""

import json
import os
import sys
import urllib.error
import urllib.request

# Mail en deux langues (l'app est en français et en anglais) : le français d'abord, puis l'anglais.
TEMPLATE = """<div style="font-family: Georgia, serif; color: #3b2a1f; max-width: 480px">
  <h2 style="font-weight: normal">Raconte Moi Ton Histoire · Remember Me Through History</h2>
  <p>{intro}</p>
  <p lang="en" style="color: #6b5a4a">{intro_en}</p>
  <p style="font-size: 32px; letter-spacing: 6px; font-weight: bold">{{{{ .Token }}}}</p>
  <p style="color: #8a7a6a; font-size: 13px">Ce code est valable une heure. Si tu n'as rien demandé, ignore ce message.<br>
  <span lang="en">This code is valid for one hour. If you didn't ask for anything, ignore this message.</span></p>
</div>"""

SMTP_USER = os.environ.get("GMAIL_SMTP_USER", "").strip()
SMTP_PASS = os.environ.get("GMAIL_APP_PASSWORD", "").strip()
HAS_SMTP = bool(SMTP_USER and SMTP_PASS)

# Les livres gérés (proches sans téléphone) sont créés en SQL et ne dépendent pas de ces réglages.
BASE = {
    # Mode démo.
    "external_anonymous_users_enabled": True,
    "rate_limit_anonymous_users": 30,
    # E-mail + mot de passe : seulement si les codes peuvent partir (sinon personne ne confirmerait).
    "external_email_enabled": HAS_SMTP,
    "mailer_autoconfirm": False,
    "mailer_otp_length": 6,
    "mailer_otp_exp": 3600,
    "password_min_length": 8,
    "external_phone_enabled": False,
    # Relier Google à un compte démo (passage démo → compte sans perte).
    "security_manual_linking_enabled": True,
}

if HAS_SMTP:
    BASE.update(
        {
            "smtp_host": "smtp.gmail.com",
            "smtp_port": "465",
            "smtp_user": SMTP_USER,
            "smtp_pass": SMTP_PASS,
            "smtp_admin_email": SMTP_USER,
            "smtp_sender_name": "Raconte Moi Ton Histoire (RMTH)",
            "smtp_max_frequency": 30,
            "rate_limit_email_sent": 100,
        }
    )

DASHBOARD_CLIENT_ID = "385860946645-4qh09rtq4l7avnmgdt7f0e31psfb3m79.apps.googleusercontent.com"

TURNSTILE_SITE = os.environ.get("TURNSTILE_SITE_KEY", "").strip()
TURNSTILE_SECRET = os.environ.get("TURNSTILE_SECRET_KEY", "").strip()
if TURNSTILE_SITE and TURNSTILE_SECRET:
    BASE.update(
        {
            "security_captcha_enabled": True,
            "security_captcha_provider": "turnstile",
            "security_captcha_secret": TURNSTILE_SECRET,
        }
    )
else:
    BASE["security_captcha_enabled"] = False

# Connexion Google : activée dès que les secrets GOOGLE_WEB_CLIENT_ID et GOOGLE_WEB_CLIENT_SECRET
# existent dans GitHub. L'app glisse un nonce dans le jeton Google (empreinte SHA-256) et envoie la
# valeur d'origine à Supabase, qui vérifie : un jeton intercepté ne peut pas être rejoué.
if os.environ.get("GOOGLE_WEB_CLIENT_ID") and os.environ.get("GOOGLE_WEB_CLIENT_SECRET"):
    BASE.update(
        {
            "external_google_enabled": True,
            # La première adresse sert à la connexion ; la seconde (ID public) est celle du tableau de bord
            # de l'administrateur (dash.snibaw.pages.dev) : son jeton Google est accepté en plus.
            "external_google_client_id": os.environ["GOOGLE_WEB_CLIENT_ID"] + "," + DASHBOARD_CLIENT_ID,
            "external_google_secret": os.environ["GOOGLE_WEB_CLIENT_SECRET"],
            "external_google_skip_nonce_check": False,
        }
    )

# Modèles d'e-mail : refusés par Supabase tant que le projet gratuit utilise l'envoi intégré.
# Ils s'appliquent avec le SMTP personnalisé (Gmail de Snibaw).
TEMPLATES = {
    "mailer_subjects_confirmation": "Ton code pour ouvrir ton livre · Your code to open your book",
    "mailer_templates_confirmation_content": TEMPLATE.format(
        intro="Bienvenue ! Voici le code à saisir dans l'app pour confirmer ton adresse :",
        intro_en="Welcome! Here is the code to enter in the app to confirm your address:",
    ),
    "mailer_subjects_recovery": "Ton code pour changer de mot de passe · Your code to change your password",
    "mailer_templates_recovery_content": TEMPLATE.format(
        intro="Voici le code à saisir dans l'app pour choisir un nouveau mot de passe :",
        intro_en="Here is the code to enter in the app to choose a new password:",
    ),
    "mailer_subjects_magic_link": "Ton code pour retrouver ton livre · Your code to find your book",
    "mailer_templates_magic_link_content": TEMPLATE.format(
        intro="Voici le code à saisir dans l'app pour retrouver ton livre :",
        intro_en="Here is the code to enter in the app to find your book:",
    ),
    "mailer_subjects_email_change": "Ton code pour sauvegarder ton livre · Your code to save your book",
    "mailer_templates_email_change_content": TEMPLATE.format(
        intro="Voici le code à saisir dans l'app pour relier cette adresse à ton livre :",
        intro_en="Here is the code to enter in the app to link this address to your book:",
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


def query(sql):
    ref = os.environ["SUPABASE_PROJECT_REF"]
    req = urllib.request.Request(
        f"https://api.supabase.com/v1/projects/{ref}/database/query",
        data=json.dumps({"query": sql}).encode(),
        headers={
            "Authorization": "Bearer " + os.environ["SUPABASE_ACCESS_TOKEN"],
            "Content-Type": "application/json",
        },
        method="POST",
    )
    try:
        with urllib.request.urlopen(req, timeout=60) as resp:
            return resp.status, ""
    except urllib.error.HTTPError as e:
        return e.code, e.read().decode(errors="replace")


def publish_site_key():
    """Clé de site Turnstile (publique) lue par l'app au démarrage ; vide = pas de captcha."""
    key = TURNSTILE_SITE.replace("'", "") if TURNSTILE_SECRET else ""
    status, body = query(
        "insert into public.app_config (key, value, updated_at) "
        f"values ('turnstile_site_key', to_jsonb('{key}'::text), now()) "
        "on conflict (key) do update set value = excluded.value, updated_at = now();"
    )
    if status >= 300:
        print("Clé Turnstile non publiée :", status, body)
        sys.exit(1)
    print("Captcha Turnstile " + ("activé." if key else "absent (secrets TURNSTILE_* manquants)."))


def main():
    publish_site_key()
    if not HAS_SMTP:
        print("Secrets GMAIL_* absents : connexion par e-mail laissée fermée.")
    status, body = patch({**BASE, **TEMPLATES})
    if status < 300:
        print("Réglages d'authentification et modèles d'e-mail appliqués.")
        return
    if "entitlement_required" in body:
        print("Modèles d'e-mail non appliqués : il faut d'abord un SMTP personnalisé.")
        status, body = patch(BASE)
        if status < 300:
            print("Réglages appliqués sans modèles d'e-mail" + (", Google activé." if "external_google_enabled" in BASE else "."))
            return
    print("Refus de l'API Supabase :", status, body)
    sys.exit(1)


if __name__ == "__main__":
    main()
