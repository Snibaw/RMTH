"""Recopie les chapitres et les questions de l'ancienne API vers Supabase.

Passe par l'API de gestion Supabase (HTTPS), avec SUPABASE_ACCESS_TOKEN et SUPABASE_PROJECT_REF.
Idempotent : relancer met à jour les lignes existantes sans toucher aux réponses.
"""

import json
import os
import urllib.request

OLD_API = "https://rmth.alexpedia.fr/api/"


def fetch(path):
    req = urllib.request.Request(OLD_API + path, headers={"Accept": "application/json"})
    with urllib.request.urlopen(req, timeout=60) as resp:
        return json.load(resp)["data"]


def lit(value):
    if value is None or value == "":
        return "null"
    return "'" + str(value).replace("'", "''") + "'"


def run_sql(query):
    ref = os.environ["SUPABASE_PROJECT_REF"]
    req = urllib.request.Request(
        f"https://api.supabase.com/v1/projects/{ref}/database/query",
        data=json.dumps({"query": query}).encode(),
        headers={
            "Authorization": "Bearer " + os.environ["SUPABASE_ACCESS_TOKEN"],
            "Content-Type": "application/json",
        },
        method="POST",
    )
    with urllib.request.urlopen(req, timeout=120) as resp:
        return resp.read()


def main():
    categories = fetch("categories")
    questions = fetch("questions")

    for pos, c in enumerate(categories):
        run_sql(
            "insert into public.categories (id, title, icon_background_color, page_background_color, icon, position) "
            f"values ({int(c['id'])}, {lit(c.get('title') or 'Chapitre')}, {lit(c.get('iconBackgroundColor'))}, "
            f"{lit(c.get('pageBackgroundColor'))}, {lit(c.get('name'))}, {pos}) "
            "on conflict (id) do update set title = excluded.title, "
            "icon_background_color = excluded.icon_background_color, "
            "page_background_color = excluded.page_background_color, "
            "icon = excluded.icon, position = excluded.position;"
        )

    rows = []
    for pos, q in enumerate(questions):
        full = q.get("fullTitle") or q.get("shortTitle") or ""
        short = q.get("shortTitle") or full
        rows.append(f"({int(q['id'])}, {int(q['categoryId'])}, {lit(short)}, {lit(full)}, {pos})")
    if rows:
        run_sql(
            "insert into public.questions (id, category_id, short_title, full_title, position) values "
            + ",\n".join(rows)
            + " on conflict (id) do update set category_id = excluded.category_id, "
            "short_title = excluded.short_title, full_title = excluded.full_title, position = excluded.position;"
        )

    print(f"{len(categories)} chapitres et {len(questions)} questions recopiés.")


if __name__ == "__main__":
    main()
