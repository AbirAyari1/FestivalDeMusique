-- ============================================================
-- L6 - DISTRIBUTION : 00 · création des comptes (connexion SYSTEM)
-- À lancer une fois, avant 01_mesures_oracle.sql.
-- Ré-exécutable : supprime d'abord les comptes s'ils existent.
--
-- Un schéma par site (fragments), un schéma central (vues globales,
-- liens) et un schéma de secours (réplique). Les mots de passe sont
-- ceux utilisés par les liens de 03_liens_vues_oracle.sql.
-- ============================================================

SET SERVEROUTPUT ON;

BEGIN
  FOR u IN (SELECT username FROM dba_users
            WHERE username IN ('NORD_USER', 'SUD_USER', 'EST_USER',
                               'CENTRAL_USER', 'DONNEES_USER')) LOOP
    EXECUTE IMMEDIATE 'DROP USER ' || u.username || ' CASCADE';
  END LOOP;
END;
/

CREATE USER nord_user    IDENTIFIED BY nord_pass    QUOTA UNLIMITED ON users;
CREATE USER sud_user     IDENTIFIED BY sud_pass     QUOTA UNLIMITED ON users;
CREATE USER est_user     IDENTIFIED BY est_pass     QUOTA UNLIMITED ON users;
CREATE USER central_user IDENTIFIED BY central_pass QUOTA UNLIMITED ON users;
CREATE USER donnees_user IDENTIFIED BY donnees_pass QUOTA UNLIMITED ON users;

-- Sites : créer leurs fragments (CTAS) et les lire
GRANT CREATE SESSION, CREATE TABLE TO nord_user, sud_user, est_user;

-- SPECTATEUR est protégée par une politique de masquage (L5, DBMS_REDACT).
-- Oracle refuse alors toute copie CTAS de la table, même pour un compte
-- qui n'est pas visé par la politique :
--   ORA-28081: Insufficient privileges. The command references a redacted object.
-- Chaque site détient légitimement les coordonnées de ses spectateurs
-- (le fragment est filtré par id_scene) : on l'exempte du masquage.
GRANT EXEMPT REDACTION POLICY TO nord_user, sud_user, est_user;

-- Siège : liens distants, vues globales, procédure de bascule
GRANT CREATE SESSION, CREATE DATABASE LINK, CREATE VIEW, CREATE PROCEDURE
  TO central_user;

-- Secours : copie statique des concerts Nord
GRANT CREATE SESSION, CREATE TABLE TO donnees_user;

-- La copie de secours lit le fragment Nord : le droit est donné en
-- SYSTEM car la table nord_user.concert n'existe qu'après 02.
-- (voir 04_panne_reprise_oracle.sql, partie A0)

SELECT username, account_status FROM dba_users
WHERE username IN ('NORD_USER', 'SUD_USER', 'EST_USER', 'CENTRAL_USER', 'DONNEES_USER')
ORDER BY username;
