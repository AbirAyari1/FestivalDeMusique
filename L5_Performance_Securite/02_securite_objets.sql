-- ============================================================
-- L5 - SECURITE (1/3) : objets créés dans le schéma festival
-- Connexion : festival
-- A lancer avant 03_securite_system.sql
--
-- On crée :
--   - V_BILLETS_CONSULT : vue sans données personnelles
--   - COMPTE_SITE       : table qui dit quel compte gère quelle scène
--   - F_VPD_SITE        : fonction utilisée par la VPD
-- ============================================================

-- ------------------------------------------------------------
-- 1. Vue de restriction
-- Contient ce qu'il faut pour analyser les ventes mais pas le nom,
-- le prénom, l'email ou le téléphone. On garde juste id_spectateur
-- pour pouvoir compter les clients sans savoir qui ils sont.
-- ------------------------------------------------------------
CREATE OR REPLACE VIEW V_BILLETS_CONSULT AS
SELECT b.id_billet,
       b.date_billet,
       b.nb_places,
       b.montant,
       b.statut,
       b.id_billet_groupe,
       b.id_spectateur,
       c.id_concert,
       c.libelle   AS concert,
       c.categorie,
       c.debut,
       s.nom       AS scene
FROM BILLET b
JOIN CONCERT c ON c.id_concert = b.id_concert
JOIN SCENE   s ON s.id_scene   = c.id_scene;

-- ------------------------------------------------------------
-- 2. Table compte -> scène
-- On a préféré une table plutôt que d'écrire les id en dur dans la
-- fonction : pour ajouter un compte il suffit d'un INSERT.
-- ------------------------------------------------------------
BEGIN
  FOR t IN (SELECT table_name FROM user_tables WHERE table_name = 'COMPTE_SITE') LOOP
    EXECUTE IMMEDIATE 'DROP TABLE COMPTE_SITE PURGE';
  END LOOP;
END;
/

CREATE TABLE COMPTE_SITE (
  compte    VARCHAR2(128) NOT NULL,
  id_scene  NUMBER        NOT NULL,
  CONSTRAINT PK_COMPTE_SITE       PRIMARY KEY (compte),
  CONSTRAINT FK_COMPTE_SITE_SCENE FOREIGN KEY (id_scene) REFERENCES SCENE (id_scene)
);

INSERT INTO COMPTE_SITE (compte, id_scene)
SELECT 'SITE_NORD', id_scene FROM SCENE WHERE nom = 'Scène Nord'
UNION ALL
SELECT 'SITE_SUD',  id_scene FROM SCENE WHERE nom = 'Scène Sud'
UNION ALL
SELECT 'SITE_EST',  id_scene FROM SCENE WHERE nom = 'Scène Est';
COMMIT;

SELECT cs.compte, cs.id_scene, s.nom
FROM COMPTE_SITE cs JOIN SCENE s ON s.id_scene = cs.id_scene
ORDER BY cs.compte;

-- ------------------------------------------------------------
-- 3. Fonction VPD
-- Oracle l'appelle à chaque requête sur une table protégée et ajoute
-- le texte renvoyé dans le WHERE.
--   - compte présent dans COMPTE_SITE -> filtre sur sa scène
--   - compte SITE_xxx pas dans la table -> '1 = 0' (il ne voit rien)
--   - autres comptes (festival, system...) -> NULL = pas de filtre
-- ------------------------------------------------------------
CREATE OR REPLACE FUNCTION F_VPD_SITE (p_schema IN VARCHAR2,
                                       p_objet  IN VARCHAR2)
RETURN VARCHAR2
IS
  v_compte VARCHAR2(128) := SYS_CONTEXT('USERENV', 'SESSION_USER');
  v_scene  COMPTE_SITE.id_scene%TYPE;
BEGIN
  BEGIN
    SELECT id_scene INTO v_scene FROM COMPTE_SITE WHERE compte = v_compte;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      IF v_compte LIKE 'SITE\_%' ESCAPE '\' THEN
        RETURN '1 = 0';
      END IF;
      RETURN NULL;
  END;

  -- BILLET n'a pas id_scene, on passe par le concert
  IF p_objet = 'BILLET' THEN
    RETURN 'id_concert IN (SELECT id_concert FROM ' || p_schema
           || '.CONCERT WHERE id_scene = ' || v_scene || ')';
  ELSIF p_objet IN ('CONCERT', 'SPECTATEUR') THEN
    RETURN 'id_scene = ' || v_scene;
  END IF;
  RETURN '1 = 0';
END F_VPD_SITE;
/

-- vérif
SELECT object_name, object_type, status
FROM user_objects
WHERE object_name IN ('V_BILLETS_CONSULT', 'COMPTE_SITE', 'F_VPD_SITE')
ORDER BY object_type, object_name;
