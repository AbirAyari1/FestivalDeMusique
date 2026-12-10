SET PAGESIZE 100
SET LINESIZE 180
SET FEEDBACK ON

-- 1. Nombre de spectateurs par site
SELECT id_scene,
       COUNT(*) AS nb_spectateurs
FROM SPECTATEUR
GROUP BY id_scene
ORDER BY id_scene;

-- 2. Nombre de billets et montant par site
SELECT c.id_scene,
       COUNT(*) AS nb_billets,
       COUNT(DISTINCT b.id_concert) AS nb_concerts,
       SUM(b.montant) AS montant_total
FROM BILLET b
JOIN CONCERT c ON c.id_concert = b.id_concert
GROUP BY c.id_scene
ORDER BY c.id_scene;

-- 3. Correspondance des sites
SELECT id_scene, nom, ville
FROM SCENE
ORDER BY id_scene;
