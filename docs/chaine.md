# Chaîne de livraison des dépôts privés

Un dépôt privé de memolabs-dev contient `.github/workflows/chaine.yml`, copie de
[`templates/chaine.yml`](../templates/chaine.yml), posée par `/new-project`. Elle appelle
[`.github/workflows/chaine.yml`](../.github/workflows/chaine.yml), qui tourne sur les runners du lab
(`lab-vps-memolabs`, dans lab-infra `plateforme/ci`). Plan et critères : lab-infra
`docs/chaine-organisation.md`.

## Ce qui tourne

| Job | Quand | Ce qu'il fait | Bloque si |
|---|---|---|---|
| plan | toujours | lit par l'API la présence de `package.json`, `pyproject.toml`, `Dockerfile` | |
| checks | projet npm ou uv | npm : `npm ci`, `lint`, `test`, `build` s'ils existent ; uv : `uv sync`, ruff et pytest s'ils sont installés | un échec |
| scans | toujours | OSV-Scanner (failles connues des dépendances), Semgrep `p/default` | une faille connue, une règle de gravité ERROR |
| image-check | PR, si Dockerfile | kaniko construit sans pousser, sans secret | l'image ne se construit pas |
| image | main, contrôles verts | kaniko pousse `ghcr.io/<dépôt>:<sha12>` et `:main` | |
| sign | après image | cosign signe l'empreinte, puis la vérifie | clé absente ou signature fausse |

Ensuite, côté lab-infra : Renovate voit la nouvelle empreinte de `:main` et ouvre la PR de mise en
ligne ; `scans.sh` y bloque une faille CRITICAL corrigée ; Kyverno refuse une image non signée ;
Flux déploie.

## Accepter un constat en connaissance de cause

- OSV-Scanner : une entrée dans `osv-scanner.toml` à la racine, avec la raison et une date de fin
  (`[[IgnoredVulns]]`, `id`, `ignoreUntil`, `reason`).
- Semgrep : `# nosemgrep: <règle>` sur la ligne, avec la raison en commentaire.

## Secrets

Le job `sign` lit `COSIGN_PRIVATE_KEY`, `COSIGN_PASSWORD` et `COSIGN_PUBLIC_KEY`, secrets du dépôt
(sur l'offre gratuite, un dépôt privé ne lit pas les secrets de l'organisation). Aucun autre job
ne les reçoit, et `sign` n'exécute pas le code du dépôt.

Une personne qui peut pousser une branche du dépôt peut quand même lire ces secrets, en modifiant
le workflow dans sa PR : GitHub ne les retire qu'aux PR venant d'un fork, et l'offre gratuite n'a
pas de secrets réservés à main dans un dépôt privé. C'est pourquoi chaque dépôt a sa propre paire
de clés, créée par `/new-project` : sa clé ne fait admettre par le cluster que l'image de ce dépôt.

## Ce qui sort du runner

Le téléchargement des règles Semgrep et des dépendances du projet, et la liste des dépendances
(nom et version) envoyée à l'API publique d'OSV. Le code ne part nulle part : ni compte Semgrep,
ni service tiers, ni IA.
