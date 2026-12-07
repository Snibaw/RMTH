# Passer à une clé de signature définitive

Aujourd'hui, l'APK est signé avec la clé de debug du PC (secret `DEBUG_KEYSTORE_B64`). Ça marche, mais cette clé n'est pas faite pour être publiée : pour le Play Store ou une diffusion large, il faut une clé à soi, gardée précieusement.

**Attention :** changer de clé change la signature de l'APK. Les téléphones qui ont l'ancienne version devront **désinstaller puis réinstaller** l'app une fois (les pages restent sur le serveur, rien n'est perdu), et la connexion Google doit connaître la nouvelle empreinte avant la publication.

## 1. Créer la clé (une seule fois, sur le PC)

```powershell
keytool -genkey -v -keystore $env:USERPROFILE\rmth-upload.jks -keyalg RSA -keysize 2048 -validity 10000 -alias rmth
```

Garder ce fichier et son mot de passe en lieu sûr (gestionnaire de mots de passe + une copie hors du PC). **Une clé perdue ne se remplace pas.**

## 2. Déclarer l'empreinte à Google

```powershell
keytool -list -v -keystore $env:USERPROFILE\rmth-upload.jks -alias rmth
```

Copier la ligne `SHA1:` et l'ajouter dans Google Cloud Console › API et services › Identifiants, sur un **nouvel identifiant OAuth Android** (package `fr.rmth.raconte_moi_ton_histoire`). Garder l'ancien tant que des téléphones utilisent l'ancienne version.

## 3. Donner la clé au workflow GitHub

Dans le dépôt › Settings › Secrets and variables › Actions, ajouter :

| Secret | Valeur |
|---|---|
| `UPLOAD_KEYSTORE_B64` | le fichier en base64 : `[Convert]::ToBase64String([IO.File]::ReadAllBytes("$env:USERPROFILE\rmth-upload.jks"))` |
| `UPLOAD_KEYSTORE_PASSWORD` | le mot de passe de la clé |
| `UPLOAD_KEY_ALIAS` | `rmth` |
| `UPLOAD_KEY_PASSWORD` | facultatif, si différent du précédent |

Le prochain APK publié sera signé avec la nouvelle clé. Sans ces secrets, rien ne change.

## 4. Construire en local avec la clé (facultatif)

Créer `android/key.properties` (ignoré par git) :

```
storeFile=C:/Users/<toi>/rmth-upload.jks
storePassword=...
keyAlias=rmth
keyPassword=...
```
