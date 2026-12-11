# ADR-01 · Garantir le forfait multi-scènes « tout ou rien » dans un package Oracle qui verrouille chaque concert

**Statut :** accepté le 01/11/2026 (package `PKG_FORFAIT`, L4).

**Contrainte imposée :** aucune contrainte particulière n'a été communiquée au groupe 04. Nous retenons celle que le sujet fixe pour l'opération groupée : le forfait multi-scènes est enregistré **en entier ou pas du tout**, et **refuse la sur-réservation** (livrable L4). Elle écarte toute option qui pourrait vendre plus de places que la jauge, même temporairement (option D), et pèse contre une option qui dépend de la disponibilité de chaque site (option B).

## 1. Contexte

Un forfait réunit 2 à 4 billets sur des concerts de scènes différentes. Il doit être enregistré en entier ou pas du tout, et il ne doit jamais vendre plus de places que la jauge (règles de gestion 7 et 14). Nos données comptent **2 712 opérations groupées** (924 de 2 billets, 910 de 3 billets, 878 de 4 billets, soit 8 090 billets). Parmi elles, **1 908 engagent au moins deux sites (C8)**. La mise en vente concentre la charge : **15 661 opérations le 18/03/2026 (C4)**, soit 4,07 % de toutes les opérations valides en une seule journée (Q10). Ce jour-là, on compte jusqu'à 693 opérations par heure, et jusqu'à 9 achats dans la même minute sur un même concert (concert 82, 19 h 30). Les données sources contiennent déjà **30 concerts en sur-réservation (C7)**, de 1 à 3 places chacun : sans protection, l'erreur se produit réellement.

## 2. Options envisagées

- **A. Package PL/SQL sur la base centrale** : une transaction avec un `SAVEPOINT`, puis un `SELECT … FOR UPDATE` sur chaque ligne CONCERT, dans l'ordre croissant des identifiants. On recompte ensuite les places et on insère le billet. Le moindre refus provoque un `ROLLBACK TO SAVEPOINT`.
- **B. Transaction distribuée sur les fragments par site** (L6) : chaque billet est écrit dans le schéma de son site (NORD, SUD, EST) à travers les liens de base de données. La validation se fait en deux phases.
- **C. MongoDB** : une transaction multi-documents sur un cluster shardé. Un document par concert porte un compteur de places, décrémenté par un `$inc` conditionnel.
- **D. Redis en amont** : un compteur de places par concert, décrémenté de façon atomique par un script Lua pendant le pic. Les billets sont écrits ensuite dans Oracle, de façon asynchrone.

## 3. Critères

| Critère | A · package + verrou | B · 2PC sur fragments | C · MongoDB | D · Redis + différé |
|---|---|---|---|---|
| Cohérence | ++ (ORA-20002 mesuré, aucun billet partiel) | ++ (2PC) | + (transaction multi-shards) | − (Redis et Oracle peuvent diverger) |
| Disponibilité | − (serveur central unique) | −− (un site en panne bloque le forfait : ORA-28000, L6) | + (replica sets) | ++ |
| Latence au pic | + (attente seulement sur un même concert, 9 achats/min au plus) | − (allers-retours entre sites) | + | ++ (en mémoire) |
| Volumétrie (693 opérations/h au pic) | ++ | + | ++ | ++ |
| Coût | ++ (déjà en place) | − (liens à surveiller) | − (cluster en plus) | − (deux systèmes) |
| Sécurité, chiffrement | ++ (audit, VPD, masquage) | + | + (à configurer) | − (données en mémoire) |

## 4. Mesures

- **Anomalie reproduite** (`L4_Fiabilite/02_session_A.sql` et `03_session_B.sql`, concert de test 900001 de 10 places ; relance du 11/12/2026 dans `L4_Fiabilite/preuves_relance_kit_neuf/`) : avec `acheter_forfait_sans_verrou`, B voit encore 10 places restantes, et **12 places sont vendues pour 10**. Avec `acheter_forfait`, `v$session` montre B en attente `enq: TX - row lock contention`, bloquée par A. Au `COMMIT` de A, B reçoit **ORA-20002 : 6 place(s) demandée(s), 4 restante(s) sur 10**.
- **Tout ou rien** : les 11 tests automatiques de `01_fiabilite.sql` affichent tous OK sur un kit neuf. T3 : un forfait qui dépasse la jauge du concert 900002 est refusé (-20002). T4 : le billet du même forfait sur le concert 900001 a bien été annulé, et le concert reste à 2 places. T11 : rien n'est écrit dans le journal d'audit pour le forfait refusé.
- **Coût du recomptage** : la requête R3 de L5 (`places_restantes`) ne lit plus la table BILLET grâce à l'index couvrant `(id_concert, statut, nb_places)`. Les blocs lus passent de **396 à 4** par appel (Buffers de `DBMS_XPLAN`).
- **Indisponibilité d'un site** (L6, `04_panne_reprise_oracle.sql`) : le compte NORD_USER verrouillé renvoie **ORA-28000**. Avec l'option B, tout forfait qui touche la scène Nord échouerait.
- **Données sources** : C7 = 30 concerts déjà en sur-réservation. Ces lignes sont conservées et tracées, pas corrigées (README, partie 4).

## 5. Décision

Nous choisissons **A** : un forfait doit rester exact même en plein pic, et le package central le garantit avec un verrou par concert, sans dépendre de la disponibilité des sites. L'attente mesurée ne concerne que les achats simultanés d'un même concert.

## 6. Conséquences et risques

- **Ce qui devient facile** : l'atomicité est prouvée par les tests, chaque billet passe par le journal d'audit et la règle de capacité se trouve à un seul endroit.
- **Ce qui devient difficile** : toute écriture de billet doit passer par le package. Le trigger `TRG_BILLET_TRANSITION` refuse l'ajout de places en dehors du package.
- **Risque : un interblocage entre deux forfaits.** Parade : verrouiller les concerts dans l'ordre croissant de leur identifiant.
- **Risque : la file d'attente sur un concert très demandé au pic.** Parade : la transaction reste courte et le recomptage est couvert par un index (R3).
- **Risque : une panne du serveur central bloque toutes les ventes.** C'est accepté pour un festival à trois scènes.
- **Seuil de révision :** si un même concert dépasse **60 achats par minute** (contre 9 mesurés le 18/03/2026), ou si l'attente sur le verrou dépasse 2 secondes, nous reprendrons l'option D : Redis réserve les places, et Oracle reste la référence.

## 7. Volet RGPD

- **Données personnelles concernées** : l'identifiant du spectateur, ses concerts, ses dates d'achat, ses montants et son statut. `AUDIT_BILLET` garde aussi le compte et la session.
- **Minimisation (qui voit quoi)** : le package ne manipule que des identifiants. Les analystes passent par `V_BILLETS_CONSULT`, sans nom, e-mail ni téléphone. Les gestionnaires de site ne voient que leur scène (VPD), avec l'e-mail et le téléphone masqués (Data Redaction, L5).
- **Durée de conservation** : les billets sont des pièces comptables, conservées 10 ans (article L123-22 du Code de commerce). Le journal d'audit est purgé après **1 an** par une tâche planifiée `DELETE … WHERE date_action < …`.
- **Effacement** : pour un spectateur qui exerce son droit, on supprime ou on anonymise PERSONNE et SPECTATEUR. Les billets sont gardés sous un identifiant anonymisé, pour la comptabilité. L'effacement concerne aussi les fragments de L6 (copies CTAS par site, à traiter dans chaque schéma) et la collection MongoDB `spectateurs`. Dans les sauvegardes, la donnée disparaît à leur rotation, avec un délai à inscrire au registre des traitements.
- **Localisation et transferts** : une base unique, hébergée dans l'Union européenne, sans transfert hors UE. Les connexions client sont chiffrées en transit, et les données sont chiffrées au repos (TDE en production).

## 8. Liens

L1 (règles 7, 14, 15), L4 (`PKG_FORFAIT`, triggers, sessions A et B), L5 (R3, VPD, masquage), L6 (panne Nord), ADR-02.
