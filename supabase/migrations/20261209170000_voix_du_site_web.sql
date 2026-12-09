-- Site web : la voix enregistrée dans un navigateur arrive en WebM (Opus).
-- Les téléphones Android savent la lire. Le reste ne change pas.
update storage.buckets
set allowed_mime_types = array['image/jpeg', 'audio/mp4', 'audio/m4a', 'audio/x-m4a', 'audio/aac', 'audio/webm']
where id = 'media';
