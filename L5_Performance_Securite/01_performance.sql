-- ============================================================
-- L5 - PERFORMANCE
-- Connexion : festival
-- Prérequis : L1 + L2 chargés, 00_droits_system.sql lancé
--
-- Pour chaque requête on fait :
--   1. exécution avec le hint GATHER_PLAN_STATISTICS
--   2. affichage du plan réel avec DBMS_XPLAN.DISPLAY_CURSOR
--   3. création de l'index
--   4. on relance et on compare
-- On compare la colonne Buffers (blocs lus) sur la ligne Id 0.
-- Attention : SERVEROUTPUT doit être à OFF, sinon DISPLAY_CURSOR
-- affiche le plan du dernier appel DBMS_OUTPUT et pas celui de la requête.
--
-- Le script peut être relancé (il supprime d'abord les index et la vue
-- matérialisée).
-- ============================================================

SET SERVEROUTPUT OFF
SET LINESIZE 200
SET PAGESIZE 200

-- ------------------------------------------------------------
-- 0. Nettoyage + statistiques
-- ------------------------------------------------------------
BEGIN
  FOR m IN (SELECT mview_name FROM user_mviews
            WHERE mview_name = 'MV_CA_SITE_CATEGORIE') LOOP
    EXECUTE IMMEDIATE 'DROP MATERIALIZED VIEW ' || m.mview_name;
  END LOOP;
  FOR i IN (SELECT index_name FROM user_indexes
            WHERE index_name IN ('IX_BILLET_DATE_MONTANT',
                                 'IX_BILLET_STATUT_SPECT_MONTANT',
                                 'IX_BILLET_CONCERT_STATUT_PLACES')) LOOP
    EXECUTE IMMEDIATE 'DROP INDEX ' || i.index_name;
  END LOOP;
END;
/

-- stats à jour pour que l'optimiseur fasse les bons choix
BEGIN
  DBMS_STATS.GATHER_TABLE_STATS(USER, 'BILLET',  cascade => TRUE);
  DBMS_STATS.GATHER_TABLE_STATS(USER, 'CONCERT', cascade => TRUE);
  DBMS_STATS.GATHER_TABLE_STATS(USER, 'SCENE',   cascade => TRUE);
END;
/

-- taille des tables (BILLET fait environ 2100 blocs)
SELECT table_name, num_rows, blocks
FROM user_tables
WHERE table_name IN ('BILLET', 'CONCERT', 'SCENE')
ORDER BY table_name;


-- ------------------------------------------------------------
-- R1 : billets vendus le 18/03/2026 (le jour le plus chargé, cf C4)
--
-- Sans index sur date_billet, Oracle lit toute la table.
-- On a choisi un index (date_billet, montant) plutôt que date_billet
-- seul : les billets d'un même jour sont éparpillés dans la table,
-- donc avec un index simple il faudrait quand même aller chercher
-- ~15 600 lignes dans la table. Avec montant dans l'index, Oracle
-- n'a plus besoin de lire la table du tout.
-- ------------------------------------------------------------

-- avant
SELECT /*+ GATHER_PLAN_STATISTICS */ /* R1_avant */
       COUNT(*) AS nb_billets, SUM(montant) AS chiffre_affaires
FROM BILLET
WHERE date_billet >= DATE '2026-03-18'
  AND date_billet <  DATE '2026-03-19';
SELECT plan_table_output FROM TABLE(DBMS_XPLAN.DISPLAY_CURSOR(NULL, NULL, 'ALLSTATS LAST'));

CREATE INDEX IX_BILLET_DATE_MONTANT ON BILLET (date_billet, montant);

-- après (on doit avoir un INDEX RANGE SCAN sans accès à BILLET)
SELECT /*+ GATHER_PLAN_STATISTICS */ /* R1_apres */
       COUNT(*) AS nb_billets, SUM(montant) AS chiffre_affaires
FROM BILLET
WHERE date_billet >= DATE '2026-03-18'
  AND date_billet <  DATE '2026-03-19';
SELECT plan_table_output FROM TABLE(DBMS_XPLAN.DISPLAY_CURSOR(NULL, NULL, 'ALLSTATS LAST'));


-- ------------------------------------------------------------
-- R2 : meilleurs clients (= requête Q3 du L2)
-- spectateurs qui ont dépensé au moins 5000 euros
--
-- L'index sur id_spectateur ne sert à rien ici car il manque statut
-- et montant -> full scan de la table.
-- Index (statut, id_spectateur, montant) : 3 colonnes au lieu de 8,
-- donc moins de blocs à lire. Le gain est limité parce qu'il faut
-- quand même parcourir tous les billets payés.
-- (le COUNT(*) autour sert juste à ne pas afficher des milliers de lignes)
-- ------------------------------------------------------------

-- avant
SELECT /*+ GATHER_PLAN_STATISTICS */ /* R2_avant */
       COUNT(*) AS nb_clients, MAX(total) AS plus_gros_total
FROM (SELECT id_spectateur, SUM(montant) AS total
      FROM BILLET
      WHERE statut = 'PAYE'
      GROUP BY id_spectateur
      HAVING SUM(montant) >= 5000);
SELECT plan_table_output FROM TABLE(DBMS_XPLAN.DISPLAY_CURSOR(NULL, NULL, 'ALLSTATS LAST'));

CREATE INDEX IX_BILLET_STATUT_SPECT_MONTANT ON BILLET (statut, id_spectateur, montant);

-- après
SELECT /*+ GATHER_PLAN_STATISTICS */ /* R2_apres */
       COUNT(*) AS nb_clients, MAX(total) AS plus_gros_total
FROM (SELECT id_spectateur, SUM(montant) AS total
      FROM BILLET
      WHERE statut = 'PAYE'
      GROUP BY id_spectateur
      HAVING SUM(montant) >= 5000);
SELECT plan_table_output FROM TABLE(DBMS_XPLAN.DISPLAY_CURSOR(NULL, NULL, 'ALLSTATS LAST'));


-- ------------------------------------------------------------
-- R3 : nombre de places payées pour un concert
-- C'est le calcul fait dans PKG_FORFAIT.places_restantes (L4), donc
-- il est lancé à chaque achat de forfait.
--
-- Avant : IX_BILLET_CONCERT trouve les billets du concert mais il faut
-- ensuite aller lire chaque ligne dans la table pour avoir statut et
-- nb_places (TABLE ACCESS BY INDEX ROWID).
-- Après : tout est dans l'index (id_concert, statut, nb_places).
-- Remarque : cet index commence par id_concert donc il peut aussi
-- servir pour la clé étrangère, IX_BILLET_CONCERT devient inutile.
-- On l'a gardé pour ne pas toucher au script du L2.
-- ------------------------------------------------------------

-- avant
SELECT /*+ GATHER_PLAN_STATISTICS */ /* R3_avant */
       NVL(SUM(nb_places), 0) AS places_payees
FROM BILLET
WHERE id_concert = 1
  AND statut = 'PAYE';
SELECT plan_table_output FROM TABLE(DBMS_XPLAN.DISPLAY_CURSOR(NULL, NULL, 'ALLSTATS LAST'));

CREATE INDEX IX_BILLET_CONCERT_STATUT_PLACES ON BILLET (id_concert, statut, nb_places);

-- après
SELECT /*+ GATHER_PLAN_STATISTICS */ /* R3_apres */
       NVL(SUM(nb_places), 0) AS places_payees
FROM BILLET
WHERE id_concert = 1
  AND statut = 'PAYE';
SELECT plan_table_output FROM TABLE(DBMS_XPLAN.DISPLAY_CURSOR(NULL, NULL, 'ALLSTATS LAST'));


-- ------------------------------------------------------------
-- M : vue matérialisée, CA par site et par catégorie
--
-- Ce calcul (C5, Q8) relit tous les billets à chaque fois. On le stocke
-- dans une vue matérialisée (15 lignes seulement).
-- REFRESH COMPLETE ON DEMAND : on la recalcule quand on veut (ex : la
-- nuit), les chiffres peuvent donc avoir un peu de retard, ce qui est
-- ok pour un tableau de bord.
-- ENABLE QUERY REWRITE : Oracle peut utiliser la vue tout seul quand
-- on écrit la requête sur les tables.
-- ------------------------------------------------------------

-- avant (NO_REWRITE pour forcer le calcul sur les tables)
SELECT /*+ GATHER_PLAN_STATISTICS NO_REWRITE */ /* M_avant */
       s.nom AS scene, c.categorie,
       COUNT(*) AS nb_billets, SUM(b.nb_places) AS places, SUM(b.montant) AS ca
FROM BILLET b
JOIN CONCERT c ON c.id_concert = b.id_concert
JOIN SCENE   s ON s.id_scene   = c.id_scene
WHERE b.statut = 'PAYE'
GROUP BY s.nom, c.categorie
ORDER BY s.nom, c.categorie;
SELECT plan_table_output FROM TABLE(DBMS_XPLAN.DISPLAY_CURSOR(NULL, NULL, 'ALLSTATS LAST'));

CREATE MATERIALIZED VIEW MV_CA_SITE_CATEGORIE
  BUILD IMMEDIATE
  REFRESH COMPLETE ON DEMAND
  ENABLE QUERY REWRITE
AS
SELECT s.nom AS scene, c.categorie,
       COUNT(*) AS nb_billets, SUM(b.nb_places) AS places, SUM(b.montant) AS ca
FROM BILLET b
JOIN CONCERT c ON c.id_concert = b.id_concert
JOIN SCENE   s ON s.id_scene   = c.id_scene
WHERE b.statut = 'PAYE'
GROUP BY s.nom, c.categorie;

BEGIN
  DBMS_STATS.GATHER_TABLE_STATS(USER, 'MV_CA_SITE_CATEGORIE');
END;
/

-- après (1) : lecture directe de la vue
SELECT /*+ GATHER_PLAN_STATISTICS */ /* M_apres */
       scene, categorie, nb_billets, places, ca
FROM MV_CA_SITE_CATEGORIE
ORDER BY scene, categorie;
SELECT plan_table_output FROM TABLE(DBMS_XPLAN.DISPLAY_CURSOR(NULL, NULL, 'ALLSTATS LAST'));

-- après (2) : même requête que "avant" mais sans NO_REWRITE
-- -> dans le plan on doit voir MAT_VIEW REWRITE ACCESS FULL
SELECT /*+ GATHER_PLAN_STATISTICS */ /* M_rewrite */
       s.nom AS scene, c.categorie,
       COUNT(*) AS nb_billets, SUM(b.nb_places) AS places, SUM(b.montant) AS ca
FROM BILLET b
JOIN CONCERT c ON c.id_concert = b.id_concert
JOIN SCENE   s ON s.id_scene   = c.id_scene
WHERE b.statut = 'PAYE'
GROUP BY s.nom, c.categorie
ORDER BY s.nom, c.categorie;
SELECT plan_table_output FROM TABLE(DBMS_XPLAN.DISPLAY_CURSOR(NULL, NULL, 'ALLSTATS LAST'));

-- vérif : le CA par site doit être le même que C5
SELECT scene, SUM(ca) AS ca_site
FROM MV_CA_SITE_CATEGORIE
GROUP BY scene
ORDER BY scene;

-- rafraîchissement manuel + état de la vue
BEGIN
  DBMS_MVIEW.REFRESH('MV_CA_SITE_CATEGORIE', method => 'C');
END;
/
SELECT mview_name, refresh_method, refresh_mode, staleness,
       TO_CHAR(last_refresh_date, 'DD/MM/YYYY HH24:MI:SS') AS dernier_rafraichissement,
       rewrite_enabled
FROM user_mviews
WHERE mview_name = 'MV_CA_SITE_CATEGORIE';


-- ------------------------------------------------------------
-- Récap des blocs lus par requête (depuis V$SQL)
-- NB : moyenne sur les exécutions, pour le rapport on a pris les
-- Buffers des plans ci-dessus
-- ------------------------------------------------------------
SELECT REGEXP_SUBSTR(sql_text, '/\* (R[0-9]_[a-z]+|M_[a-z]+) \*/', 1, 1, NULL, 1) AS mesure,
       ROUND(buffer_gets / NULLIF(executions, 0)) AS blocs_lus_par_execution,
       ROUND(elapsed_time / NULLIF(executions, 0) / 1000, 1) AS ms_par_execution
FROM v$sql s
WHERE parsing_schema_name = USER
  AND REGEXP_LIKE(sql_text, '/\* (R[0-9]_[a-z]+|M_[a-z]+) \*/')
  AND sql_text NOT LIKE '%v$sql%'
  AND last_active_time = (SELECT MAX(s2.last_active_time) FROM v$sql s2
                          WHERE s2.sql_id = s.sql_id)
ORDER BY 1;

-- index présents sur BILLET à la fin
SELECT index_name, LISTAGG(column_name, ', ') WITHIN GROUP (ORDER BY column_position) AS colonnes
FROM user_ind_columns
WHERE table_name = 'BILLET'
GROUP BY index_name
ORDER BY index_name;
