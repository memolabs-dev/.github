# Chaîne de livraison des dépôts privés

Un dépôt privé de memolabs-dev contient `.github/workflows/chaine.yml`, copie de
[`templates/chaine.yml`](../templates/chaine.yml), posée par `/new-project`. Elle appelle
[`.github/workflows/chaine.yml`](../.github/workflows/chaine.yml), qui tourne sur les runners du lab
(`lab-vps-memolabs`, dans lab-infra `plateforme/ci`). Plan et critères : lab-infra
`docs/chaine-organisation.md`.

## Ce qui tourne

| Job | Quand | Ce qu'il fait | Bloque si |
|---|---|---|---|
| checks | projet npm ou uv | npm : `npm ci`, `lint`, `test` s'ils existent, et `build` sans Dockerfile (sinon le job image construit le projet) ; uv : `uv sync`, ruff et pytest s'ils sont installés | un échec |
| scans | toujours | repère `package.json`, `pyproject.toml`, `Dockerfile`, puis OSV-Scanner (failles connues des dépendances), gitleaks (secrets dans le code), zizmor (workflows GitHub, gravité medium et plus), Semgrep `p/default` | une faille connue, un secret, un constat zizmor, une règle Semgrep de gravité ERROR |
| image-check | PR, si Dockerfile | kaniko construit sans pousser, sans secret | l'image ne se construit pas |
| image | main, contrôles verts | kaniko pousse `ghcr.io/<dépôt>:<sha12>` et `:main` | |
| sign | après image | cosign signe l'empreinte avec la clé du coffre du lab, puis la vérifie avec sa clé publique | le coffre refuse le jeton, ou signature fausse |

Ensuite, côté lab-infra : Renovate voit la nouvelle empreinte de `:main` et ouvre la PR de mise en
ligne ; `scans.sh` y bloque une faille CRITICAL corrigée ; Kyverno refuse une image non signée ;
Flux déploie.

## Accepter un constat en connaissance de cause

- OSV-Scanner : une entrée dans `osv-scanner.toml` à la racine, avec la raison et une date de fin
  (`[[IgnoredVulns]]`, `id`, `ignoreUntil`, `reason`).
- Semgrep : `# nosemgrep: <règle>` sur la ligne, avec la raison en commentaire.
- gitleaks : l'empreinte du constat dans `.gitleaksignore` à la racine, avec la raison en commentaire.
- zizmor : `# zizmor: ignore[<règle>]` sur la ligne, avec la raison en commentaire.

## Signature, sans clé chez GitHub

Le job `sign` n'a aucun secret. Il demande à GitHub un jeton OIDC et le présente au coffre de clés
du lab (OpenBao, lab-infra `plateforme/ci/coffre.yaml`). Le coffre ne rend un jeton de 5 minutes, qui
ne sait que signer avec la clé `memolabs-images`, que si le jeton GitHub prouve : organisation
memolabs-dev (par son identifiant), dépôt privé, ce workflow pris sur main, push (ou lancement à la
main) sur main, runner auto-hébergé. Les jobs tournent toujours sur `lab-vps-memolabs` : l'appel ne
peut pas choisir un autre runner. Une branche, une PR ou un fichier d'appel modifié n'obtient rien. La clé ne quitte jamais le coffre ; Kyverno vérifie sa
clé publique. Chaque signature est écrite dans le journal d'audit du coffre.

Le job tourne dans l'image Node épinglée, qui vérifie le certificat TLS de GitHub quand elle demande
le jeton OIDC (le `wget` de busybox ne le vérifie pas). cosign 3.1.7 y est téléchargé et contrôlé par
son empreinte, celle de la liste signée par sigstore. La clé publique du coffre figure dans le
résumé du job : c'est celle que la politique d'admission de lab-infra doit porter.

Le dépôt n'a rien à poser : le fichier d'appel donne seulement `id-token: write`.

Une seule clé signe les images de tous les dépôts : la signature dit « construit et signé par la
chaîne depuis main d'un dépôt privé de memolabs-dev », pas « image de tel dépôt ». Ce qui est signé
est ce que le build de main a produit : les `RUN` du Dockerfile tournent dans le job `image` et sont
crus comme le code de main. Ce dépôt (`.github`) porte donc la confiance de toute la chaîne : sa
branche main n'accepte que des PR.

Limite de l'offre gratuite : sans protection de branche sur un dépôt privé, une personne qui a
l'écriture peut pousser sur main. La signature prouve « construit par la chaîne depuis main »,
pas « relu ». D'où : l'écriture réservée à l'équipe, et les scans qui bloquent sur main aussi.

## Ce qui sort du runner

Le téléchargement des règles Semgrep et des dépendances du projet, et la liste des dépendances
(nom et version) envoyée à l'API publique d'OSV. Le code ne part nulle part : ni compte Semgrep,
ni service tiers, ni IA.
