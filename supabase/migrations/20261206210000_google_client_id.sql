-- Identifiant OAuth Google « Application Web » (public), lu par l'app pour la connexion Google.
insert into public.app_config (key, value, updated_at)
values ('google_web_client_id', '"594243369625-0srvj33327sg2v0qu1omtup4b5ates64.apps.googleusercontent.com"'::jsonb, now())
on conflict (key) do update set value = excluded.value, updated_at = now();
