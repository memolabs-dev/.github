# Memo Labs — GitHub automation

Gouvernance GitHub de [memolabs-dev](https://github.com/memolabs-dev).

## État réel — 13 octobre 2026

- **memo-labs-automation[bot]** : application GitHub en place ; installation initiale sur `.github` et `cuesheet`, preuve d'écriture et CI vérifiées.
- **memo-labs-guardian** : architecture et manifeste préparés, **application non encore enregistrée**. [Assistant CLI de création](scripts/register-guardian.py) utilisant le flux GitHub officiel avec consentement propriétaire, workflow de preuve préparé mais non exécuté.
- **memo-labs-release** : hypothèse pour une phase ultérieure ; aucune application créée.
- **drop-agent-bot** : compte utilisateur technique **retiré le 14 octobre 2026** des auteurs de confiance (contrat de fusion, auto-merge `cuesheet` et `uni-protocol`). Bloqué dans l'organisation par l'exigence de 2FA sécurisée ; retrait de l'organisation et révocation des jetons à faire par le propriétaire ([détail](docs/github-app-migration.md#retrait-de-drop-agent-bot-14-octobre-2026)).

## Références

- [Chaîne de livraison des dépôts privés : contrôles, scans, image signée](docs/chaine.md)
- [Repair Renovate : contrôle des PR de Renovate et réparation par Claude Code](docs/repair-renovate.md)
- [Engineering System v1 — Issues, STAR, agent queue, sécurité](docs/github-engineering-system.md)


- [Architecture cible, répartition des identités et décisions](docs/automation-architecture.md)
- [Guardian : création, permissions minimales et vérification](docs/guardian-app.md)
- [Ordre de migration et critères de sortie](docs/migration-matrix.md)
- [Audit en lecture seule des protections de branches (9 dépôts)](docs/branch-protection-baseline.md)
- [Historique du remplacement de l'ancien bot](docs/github-app-migration.md)

## Tests disponibles

- [Authentification de l'App Automation](.github/workflows/app-auth-smoke.yml)
- [Écriture par l'App Automation](.github/workflows/app-write-smoke.yml)
- [Écriture sur CUESHEET par l'App Automation](.github/workflows/app-cuesheet-smoke.yml)
- [**Guardian : preuve neutre de l'API Checks**](.github/workflows/guardian-check-smoke.yml), **manuel, inactif tant que Guardian n'est pas créé**

**Règle de sécurité :** aucun assistant ni agent ne peut annoncer une validation UNI/Aftershock simplement parce qu'un jeton de GitHub App fonctionne. Les vérifications de fond nécessitent preuves, version exacte du code et conditions d'acceptation indépendantes.
