-- ============================================================
-- L5 - SECURITE (3/3) : ce que voit chaque compte
-- A lancer après 03_securite_system.sql
--
-- Chaque bloc doit être lancé avec la connexion indiquée.
-- Dans SQL Developer : une connexion par compte (même hôte / port /
-- service FREEPDB1), choisir la connexion en haut à droite, surligner
-- le bloc et faire F5.
-- Les ORA-00942 dans certains blocs sont normales : c'est ce qu'on
-- veut montrer (accès refusé).
--
-- On lance les mêmes requêtes P1 (ventes par scène) et P2 (3 spectateurs
-- de la Scène Nord) avec chaque compte pour comparer les résultats.
-- ============================================================


-- ------------------------------------------------------------
-- Bloc 1 : festival (propriétaire)
-- connexion : festival
-- on doit voir les 3 scènes avec les CA de C5, et les coordonnées
-- en clair
-- ------------------------------------------------------------
-- P1
SELECT s.nom AS scene, COUNT(*) AS billets_payes, SUM(b.montant) AS ca
FROM FESTIVAL.BILLET b
JOIN FESTIVAL.CONCERT c ON c.id_concert = b.id_concert
JOIN FESTIVAL.SCENE   s ON s.id_scene   = c.id_scene
WHERE b.statut = 'PAYE'
GROUP BY s.nom
ORDER BY s.nom;

-- P2
SELECT id_personne, email, telephone, id_scene
FROM FESTIVAL.SPECTATEUR
WHERE id_scene = (SELECT id_scene FROM FESTIVAL.SCENE WHERE nom = 'Scène Nord')
ORDER BY id_personne
FETCH FIRST 3 ROWS ONLY;

-- P3
SELECT COUNT(*) AS spectateurs_visibles FROM FESTIVAL.SPECTATEUR;


-- ------------------------------------------------------------
-- Bloc 2 : consultant
-- connexion : consultant
-- il voit les ventes via la vue (pas de nom / email / téléphone),
-- les tables lui sont refusées (ORA-00942)
-- ------------------------------------------------------------
-- P1 sur la vue
SELECT scene, COUNT(*) AS billets_payes, SUM(montant) AS ca
FROM FESTIVAL.V_BILLETS_CONSULT
WHERE statut = 'PAYE'
GROUP BY scene
ORDER BY scene;

-- colonnes de la vue
SELECT column_name
FROM all_tab_columns
WHERE owner = 'FESTIVAL' AND table_name = 'V_BILLETS_CONSULT'
ORDER BY column_id;

-- ces 3 requêtes doivent échouer (ORA-00942)
SELECT COUNT(*) FROM FESTIVAL.BILLET;
SELECT email, telephone FROM FESTIVAL.SPECTATEUR FETCH FIRST 1 ROWS ONLY;
SELECT nom, prenom FROM FESTIVAL.PERSONNE FETCH FIRST 1 ROWS ONLY;

SELECT role FROM session_roles;


-- ------------------------------------------------------------
-- Bloc 3 : site_nord
-- connexion : site_nord
-- P1 ne doit renvoyer que la Scène Nord (même CA que pour festival).
-- P2 renvoie les mêmes spectateurs que pour festival mais avec email
-- et téléphone masqués.
-- ------------------------------------------------------------
-- P1 (même requête que festival, sans filtre sur la scène)
SELECT s.nom AS scene, COUNT(*) AS billets_payes, SUM(b.montant) AS ca
FROM FESTIVAL.BILLET b
JOIN FESTIVAL.CONCERT c ON c.id_concert = b.id_concert
JOIN FESTIVAL.SCENE   s ON s.id_scene   = c.id_scene
WHERE b.statut = 'PAYE'
GROUP BY s.nom
ORDER BY s.nom;

-- P2
SELECT id_personne, email, telephone, id_scene
FROM FESTIVAL.SPECTATEUR
WHERE id_scene = (SELECT id_scene FROM FESTIVAL.SCENE WHERE nom = 'Scène Nord')
ORDER BY id_personne
FETCH FIRST 3 ROWS ONLY;

-- P3 : seulement les spectateurs de la Scène Nord
SELECT COUNT(*) AS spectateurs_visibles FROM FESTIVAL.SPECTATEUR;

-- P4 : la VPD marche aussi à travers la vue
SELECT scene, COUNT(*) AS billets FROM FESTIVAL.V_BILLETS_CONSULT GROUP BY scene;

-- P5 : on demande les concerts de la Scène Sud -> 0
SELECT COUNT(*) AS concerts_sud_vus
FROM FESTIVAL.CONCERT
WHERE id_scene = (SELECT id_scene FROM FESTIVAL.SCENE WHERE nom = 'Scène Sud');

-- P6 : pas de droit sur PERSONNE -> ORA-00942
SELECT nom, prenom FROM FESTIVAL.PERSONNE FETCH FIRST 1 ROWS ONLY;


-- ------------------------------------------------------------
-- Bloc 4 : site_sud
-- connexion : site_sud
-- P1 : seulement la Scène Sud. P2 (spectateurs Nord) : aucune ligne.
-- ------------------------------------------------------------
-- P1
SELECT s.nom AS scene, COUNT(*) AS billets_payes, SUM(b.montant) AS ca
FROM FESTIVAL.BILLET b
JOIN FESTIVAL.CONCERT c ON c.id_concert = b.id_concert
JOIN FESTIVAL.SCENE   s ON s.id_scene   = c.id_scene
WHERE b.statut = 'PAYE'
GROUP BY s.nom
ORDER BY s.nom;

-- P2
SELECT id_personne, email, telephone, id_scene
FROM FESTIVAL.SPECTATEUR
WHERE id_scene = (SELECT id_scene FROM FESTIVAL.SCENE WHERE nom = 'Scène Nord')
ORDER BY id_personne
FETCH FIRST 3 ROWS ONLY;

-- P3
SELECT COUNT(*) AS spectateurs_visibles FROM FESTIVAL.SPECTATEUR;


-- ------------------------------------------------------------
-- Bloc 5 : journal d'audit
-- connexion : system
-- on doit retrouver les lectures de SITE_NORD / SITE_SUD (return_code
-- 0) et les tentatives refusées du consultant (return_code 2004).
-- Pas de lignes pour festival car la politique ne vise que les comptes
-- de test.
-- Remarque : on filtre sur l'objet et les comptes. Au début on filtrait
-- sur la colonne unified_audit_policies mais elle n'était pas remplie
-- pour les lectures réussies, donc on ne les voyait pas.
-- ------------------------------------------------------------
EXEC DBMS_SESSION.SLEEP(5)

SELECT dbusername,
       action_name,
       object_name,
       return_code,
       TO_CHAR(event_timestamp, 'DD/MM HH24:MI:SS') AS heure,
       SUBSTR(sql_text, 1, 80) AS requete
FROM unified_audit_trail
WHERE object_schema = 'FESTIVAL'
  AND object_name   = 'SPECTATEUR'
  AND dbusername IN ('CONSULTANT', 'SITE_NORD', 'SITE_SUD', 'SITE_EST')
  AND event_timestamp > SYSTIMESTAMP - INTERVAL '1' DAY
ORDER BY event_timestamp;
