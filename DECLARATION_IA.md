# Déclaration d'usage de l'IA générative — Groupe 04

## 1. Outils utilisés et usages

- **Pendant le développement (octobre à décembre 2026)**, comme le déclarait déjà notre README : aide à la compréhension de notions SQL et Oracle, aide au diagnostic d'erreurs d'exécution, clarification des méthodes de chargement et de normalisation, reformulation de la documentation. L'outil identifiable dans le dépôt est **Claude (Anthropic)**, qui a aidé à recaler le livrable L4 sur `main` (commit du 06/12, mention `Co-Authored-By: Claude`).
- **Pour la finalisation (11/12/2026)**, **Claude (Anthropic)** a servi à relire le rendu par rapport au sujet, à relancer tous les scripts sur un kit neuf, à rédiger les ADR et à mettre en forme le rapport (détail en partie 3).

## 2. Ce qui vient de l'équipe

L'historique Git (26/10 → 11/12/2026, quatre auteurs) en témoigne :

- **le modèle** (règles de gestion, MCD, MLD, script avec contraintes nommées) ;
- **le chargement** et le traitement des défauts des CSV, les valeurs **C1 à C9** avec leur double vérification sur les CSV, et les 10 requêtes métier ;
- **la normalisation** (fichier à plat, dépendances, 3NF, dénormalisations) ;
- **la fiabilité** (`PKG_FORFAIT`, triggers, scénario de concurrence en deux sessions) ;
- **la performance et la sécurité** (index, vue matérialisée, rôles, VPD, masquage, audit) ;
- **la distribution** (fragmentation, liens, vues globales, panne et reprise, sharding MongoDB) et **le NoSQL** (MongoDB, Redis, comparaison des 5 moteurs).

Les choix de conception sont aussi ceux de l'équipe : le verrou par concert, la clé de sharding `{SITE, ID_PERSONNE}`, l'index couvrant de R1.

## 3. Ce que l'IA a produit à partir de ces résultats (11/12/2026)

- **Les textes des ADR-01 et ADR-02**, à partir des décisions et des mesures de l'équipe. Ils sont complétés par des mesures calculées sur nos fichiers : 9 achats par minute au plus sur un concert le jour du pic, 6,3 % d'opérations hors du site du spectateur, routage SINGLE_SHARD ou SHARD_MERGE, documents orphelins.
- **La mise en forme du rapport** (tableaux par livrable), ce journal complété et cette déclaration.
- **La relance complète sur un kit neuf.** Elle a fait apparaître trois manques, corrigés : le script de création du schéma festival, celui des comptes de L6 (avec les droits `EXEMPT REDACTION POLICY` et la lecture pour la copie de secours) et le fichier docker compose du cluster MongoDB. Elle a aussi fourni la mesure des blocs lus de L5.
- **Le bonus objet-relationnel** (`Bonus_Objet/`).

## 4. Ce que nous avons vérifié, gardé ou corrigé

Chaque chiffre des ADR et du rapport a été recalculé sur notre base. Les valeurs C1 à C9 de la relance sont identiques à celles du README. Les journaux d'exécution sont dans les dossiers `preuves_relance_kit_neuf/`.

## 5. Cas où l'IA s'est trompée

1. **Schéma entité-association déclaré absent.** Lors de la relecture, l'IA a affirmé que le schéma E/A manquait dans `Projet.docx`. Sa conversion du document en texte brut ne montre pas les images. Le rendu du document en PDF a montré que le schéma était bien présent. L'affirmation a été retirée.
2. **Résultat de test affirmé sans exécution.** Dans une première version de l'ADR-01, l'IA écrivait que les 11 tests de L4 étaient « tous OK » alors qu'ils n'avaient pas encore été lancés. Une relecture l'a repéré. La phrase a été remplacée, puis rétablie seulement après la relance : 11 tests sur 11 OK, journal dans `L4_Fiabilite/preuves_relance_kit_neuf/`.
3. **Mise en page du rapport.** La première version générée reprenait les styles de notre document : les tableaux s'affichaient comme une liste de lignes, sur 29 pages. Le rendu en PDF l'a montré, et le rapport a été régénéré (12 pages).
