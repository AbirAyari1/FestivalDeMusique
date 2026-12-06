# L1 · Modèle — Règles de gestion

1. Un spectateur ou un artiste est une personne physique identifiée de manière unique, possédant un nom et un prénom. Une même personne peut être à la fois spectateur et artiste.
2. Un spectateur est rattaché à une et une seule scène, ce qui permet de définir sa date d'inscription.
3. Une scène peut accueillir l'inscription de zéro, un ou plusieurs spectateurs.
4. L'adresse email, lorsqu'elle est renseignée, permet d'identifier un spectateur de manière unique.
5. Un concert est organisé sur une et une seule scène.
6. Une scène peut programmer zéro, un ou plusieurs concerts au cours du temps.
7. Tout concert possède une jauge maximale (capacité) et un prix unitaire défini. Le nombre de places confirmées ne peut pas dépasser la capacité.
8. Un billet est personnel, acheté par un seul spectateur, pour 1 à 10 places.
9. Un spectateur est libre d'acheter zéro, un ou plusieurs billets.
10. Un billet vendu donne accès à un seul concert spécifique.
11. Un concert peut donner lieu à la vente de zéro, un ou plusieurs billets.
12. La validité d'une opération de billetterie exige un montant positif ou nul, et une date d'achat antérieure ou égale au début de la ressource (le concert).
13. Un billet est soit confirmé, soit annulé.
14. Un billet "principal" peut regrouper plusieurs autres billets (zéro ou plusieurs) pour constituer une opération groupée multi-sites (forfait). Le forfait est enregistré en entier ou pas du tout.
15. Un billet "secondaire" (faisant partie d'un forfait) ne peut être rattaché qu'au maximum à un seul billet principal.
16. Un artiste peut jouer lors de zéro, un ou plusieurs concerts, et un concert fait jouer au moins un artiste.
17. Lorsqu'un artiste joue à un concert, on définit contractuellement son ordre de passage et son cachet pour cette prestation spécifique.

## Contraintes associées

| Règle | Contrainte |
|---|---|
| 1 | `PK_PERSONNE`, `FK_SPECT_PERSONNE`, `FK_ARTISTE_PERSONNE` |
| 2, 3 | `FK_SPECT_SCENE` |
| 4 | `UQ_SPECT_EMAIL`, `CK_SPECT_EMAIL` |
| 5, 6 | `FK_CONCERT_SCENE` |
| 7 | `CK_CONCERT_CAPACITE`, `CK_CONCERT_PRIX` ; capacité non dépassée : package (L4) |
| 8, 9 | `FK_BILLET_SPECT`, `CK_BILLET_PLACES` |
| 10, 11 | `FK_BILLET_CONCERT` |
| 12 | `CK_BILLET_MONTANT` ; date d'achat : trigger (L4) |
| 13 | `CK_BILLET_STATUT` |
| 14, 15 | `FK_BILLET_GROUPE` ; tout ou rien : package (L4) |
| 16, 17 | `PK_JOUER`, `FK_JOUER_ARTISTE`, `FK_JOUER_CONCERT`, `CK_JOUER_ORDRE`, `CK_JOUER_CACHET`, `UQ_JOUER_ORDRE` |
