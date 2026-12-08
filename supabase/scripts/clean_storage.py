"""Ménage du Storage : efface les photos et voix qui ne servent plus à rien.

Un fichier du bucket « media » est effacé s'il a plus d'un jour et n'est relié à rien :
ni à une page (table media), ni à une photo de profil ou de couverture. C'est le cas après
une page effacée de la corbeille, une photo de profil remplacée, un compte supprimé, ou un
envoi interrompu. Ces fichiers comptaient dans la limite du livre et restaient sur le serveur.

Utilisé par l'Action « Supabase - ménage des fichiers » (chaque nuit, avant la sauvegarde).
Variables : SUPABASE_ACCESS_TOKEN, SUPABASE_PROJECT_REF.
"""

import json
import os
import sys
import urllib.request

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from backup_storage import API, REF, service_key  # noqa: E402

QUERY = """
select o.name
from storage.objects o
where o.bucket_id = 'media'
  and o.created_at < now() - interval '1 day'
  and not exists (select 1 from public.media m where m.path = o.name)
  and not exists (select 1 from public.profiles p where p.avatar_path = o.name or p.cover_path = o.name)
order by o.name
limit 5000;
"""


def orphans():
    req = urllib.request.Request(
        f"https://api.supabase.com/v1/projects/{REF}/database/query",
        data=json.dumps({"query": QUERY}).encode(),
        headers={
            "Authorization": "Bearer " + os.environ["SUPABASE_ACCESS_TOKEN"],
            "Content-Type": "application/json",
        },
        method="POST",
    )
    with urllib.request.urlopen(req, timeout=120) as resp:
        return [row["name"] for row in json.loads(resp.read())]


def main():
    names = orphans()
    if not names:
        print("Aucun fichier orphelin.")
        return
    key = service_key()
    headers = {"Authorization": f"Bearer {key}", "apikey": key, "Content-Type": "application/json"}
    for i in range(0, len(names), 100):
        chunk = names[i : i + 100]
        req = urllib.request.Request(
            f"{API}/object/media",
            data=json.dumps({"prefixes": chunk}).encode(),
            headers=headers,
            method="DELETE",
        )
        with urllib.request.urlopen(req, timeout=120) as resp:
            resp.read()
    print(f"{len(names)} fichiers orphelins effacés.")


if __name__ == "__main__":
    main()
