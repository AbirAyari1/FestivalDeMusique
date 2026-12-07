-- ============================================================
-- L5 - SECURITE (2/3) : comptes, rôles et politiques
-- Connexion : SYSTEM
-- A lancer après 02_securite_objets.sql (sinon les GRANT sur la vue
-- échouent). Relançable : on supprime tout au début.
--
-- Comptes de test (utilisateur / mot de passe) :
--   consultant / consult  -> analyste, voit seulement la vue
--   site_nord  / nord     -> gestionnaire Scène Nord
--   site_sud   / sud      -> gestionnaire Scène Sud
--   site_est   / est      -> gestionnaire Scène Est
--
-- Ce qu'on met en place :
--   1. rôles (RBAC)
--   2. VPD : un site ne voit que ses billets / concerts / spectateurs
--   3. masquage du téléphone et de l'email pour les sites
--   4. audit des lectures sur SPECTATEUR
-- ============================================================

-- ------------------------------------------------------------
-- 0. Suppression de ce qui a été créé avant
-- ------------------------------------------------------------
BEGIN
  FOR p IN (SELECT object_name, policy_name FROM dba_policies
            WHERE object_owner = 'FESTIVAL'
              AND policy_name IN ('P_BILLET_SITE', 'P_CONCERT_SITE', 'P_SPECTATEUR_SITE')) LOOP
    DBMS_RLS.DROP_POLICY('FESTIVAL', p.object_name, p.policy_name);
  END LOOP;
  FOR p IN (SELECT object_name, policy_name FROM redaction_policies
            WHERE object_owner = 'FESTIVAL' AND policy_name = 'R_SPECTATEUR_CONTACT') LOOP
    DBMS_REDACT.DROP_POLICY('FESTIVAL', p.object_name, p.policy_name);
  END LOOP;
  -- la politique d'audit est activée par utilisateur (BY ...), il faut
  -- la désactiver pareil avant de pouvoir la supprimer
  FOR p IN (SELECT DISTINCT entity_name FROM audit_unified_enabled_policies
            WHERE policy_name = 'POL_LECTURE_SPECTATEURS') LOOP
    IF p.entity_name = 'ALL USERS' THEN
      EXECUTE IMMEDIATE 'NOAUDIT POLICY POL_LECTURE_SPECTATEURS';
    ELSE
      EXECUTE IMMEDIATE 'NOAUDIT POLICY POL_LECTURE_SPECTATEURS BY "' || p.entity_name || '"';
    END IF;
  END LOOP;
  FOR p IN (SELECT DISTINCT policy_name FROM audit_unified_policies
            WHERE policy_name = 'POL_LECTURE_SPECTATEURS') LOOP
    EXECUTE IMMEDIATE 'DROP AUDIT POLICY POL_LECTURE_SPECTATEURS';
  END LOOP;
  FOR u IN (SELECT username FROM dba_users
            WHERE username IN ('CONSULTANT', 'SITE_NORD', 'SITE_SUD', 'SITE_EST')) LOOP
    EXECUTE IMMEDIATE 'DROP USER ' || u.username || ' CASCADE';
  END LOOP;
  FOR r IN (SELECT role FROM dba_roles
            WHERE role IN ('ROLE_CONSULTATION', 'ROLE_SITE')) LOOP
    EXECUTE IMMEDIATE 'DROP ROLE ' || r.role;
  END LOOP;
END;
/

-- ------------------------------------------------------------
-- 1. Rôles et comptes
-- les droits sont donnés au rôle, puis le rôle à l'utilisateur
-- ------------------------------------------------------------

-- analyste : seulement la vue sans données perso
CREATE ROLE ROLE_CONSULTATION;
GRANT SELECT ON FESTIVAL.V_BILLETS_CONSULT TO ROLE_CONSULTATION;

CREATE USER CONSULTANT IDENTIFIED BY "consult";
GRANT CREATE SESSION, ROLE_CONSULTATION TO CONSULTANT;

-- gestionnaire de site : accès aux tables, mais filtré par la VPD
-- et avec les coordonnées masquées
CREATE ROLE ROLE_SITE;
GRANT SELECT ON FESTIVAL.BILLET            TO ROLE_SITE;
GRANT SELECT ON FESTIVAL.CONCERT           TO ROLE_SITE;
GRANT SELECT ON FESTIVAL.SCENE             TO ROLE_SITE;
GRANT SELECT ON FESTIVAL.SPECTATEUR        TO ROLE_SITE;
-- pas d'accès à PERSONNE : il y a les noms de tous les spectateurs
-- (toutes scènes confondues) et le site n'en a pas besoin
GRANT SELECT ON FESTIVAL.V_BILLETS_CONSULT TO ROLE_SITE;

CREATE USER SITE_NORD IDENTIFIED BY "nord";
CREATE USER SITE_SUD  IDENTIFIED BY "sud";
CREATE USER SITE_EST  IDENTIFIED BY "est";
GRANT CREATE SESSION, ROLE_SITE TO SITE_NORD;
GRANT CREATE SESSION, ROLE_SITE TO SITE_SUD;
GRANT CREATE SESSION, ROLE_SITE TO SITE_EST;

-- ------------------------------------------------------------
-- 2. VPD (sécurité par ligne)
-- une seule fonction pour les 3 tables, elle renvoie un filtre
-- différent selon la table
-- ------------------------------------------------------------
BEGIN
  DBMS_RLS.ADD_POLICY(object_schema   => 'FESTIVAL', object_name => 'BILLET',
                      policy_name     => 'P_BILLET_SITE',
                      function_schema => 'FESTIVAL', policy_function => 'F_VPD_SITE',
                      statement_types => 'SELECT, INSERT, UPDATE, DELETE',
                      update_check    => TRUE);
  DBMS_RLS.ADD_POLICY(object_schema   => 'FESTIVAL', object_name => 'CONCERT',
                      policy_name     => 'P_CONCERT_SITE',
                      function_schema => 'FESTIVAL', policy_function => 'F_VPD_SITE',
                      statement_types => 'SELECT, INSERT, UPDATE, DELETE',
                      update_check    => TRUE);
  DBMS_RLS.ADD_POLICY(object_schema   => 'FESTIVAL', object_name => 'SPECTATEUR',
                      policy_name     => 'P_SPECTATEUR_SITE',
                      function_schema => 'FESTIVAL', policy_function => 'F_VPD_SITE',
                      statement_types => 'SELECT, INSERT, UPDATE, DELETE',
                      update_check    => TRUE);
END;
/

-- ------------------------------------------------------------
-- 3. Masquage (Data Redaction)
-- seulement pour ceux qui ont ROLE_SITE :
--   téléphone -> 0612****** (4 premiers chiffres visibles)
--   email     -> xxxx@domaine
-- la donnée n'est pas modifiée en base, festival la voit en clair
-- ------------------------------------------------------------
BEGIN
  DBMS_REDACT.ADD_POLICY(
    object_schema          => 'FESTIVAL',
    object_name            => 'SPECTATEUR',
    policy_name            => 'R_SPECTATEUR_CONTACT',
    column_name            => 'TELEPHONE',
    function_type          => DBMS_REDACT.REGEXP,
    regexp_pattern         => '[0-9]',
    regexp_replace_string  => '*',
    regexp_position        => 5,
    regexp_occurrence      => 0,
    regexp_match_parameter => 'c',
    -- condition sur le rôle plutôt que sur les noms de comptes : un
    -- nouveau compte avec ROLE_SITE sera masqué aussi
    expression             => 'SYS_CONTEXT(''SYS_SESSION_ROLES'', ''ROLE_SITE'') = ''TRUE''');

  DBMS_REDACT.ALTER_POLICY(
    object_schema          => 'FESTIVAL',
    object_name            => 'SPECTATEUR',
    policy_name            => 'R_SPECTATEUR_CONTACT',
    action                 => DBMS_REDACT.ADD_COLUMN,
    column_name            => 'EMAIL',
    function_type          => DBMS_REDACT.REGEXP,
    regexp_pattern         => DBMS_REDACT.RE_PATTERN_EMAIL_ADDRESS,
    regexp_replace_string  => DBMS_REDACT.RE_REDACT_EMAIL_NAME,
    regexp_position        => DBMS_REDACT.RE_BEGINNING,
    regexp_occurrence      => DBMS_REDACT.RE_ALL);
END;
/

-- ------------------------------------------------------------
-- 4. Audit unifié : qui lit SPECTATEUR
-- ------------------------------------------------------------
CREATE AUDIT POLICY POL_LECTURE_SPECTATEURS ACTIONS SELECT ON FESTIVAL.SPECTATEUR;
AUDIT POLICY POL_LECTURE_SPECTATEURS
  BY CONSULTANT, SITE_NORD, SITE_SUD, SITE_EST;

-- ------------------------------------------------------------
-- 5. Vérifications
-- ------------------------------------------------------------
SELECT grantee, table_name, privilege
FROM dba_tab_privs
WHERE grantee IN ('ROLE_CONSULTATION', 'ROLE_SITE')
ORDER BY grantee, table_name;

SELECT object_name, policy_name, function, sel, ins, upd, del, enable
FROM dba_policies
WHERE object_owner = 'FESTIVAL'
ORDER BY object_name;

SELECT object_name, policy_name, expression
FROM redaction_policies
WHERE object_owner = 'FESTIVAL';

SELECT policy_name, enabled_option, entity_name
FROM audit_unified_enabled_policies
WHERE policy_name = 'POL_LECTURE_SPECTATEURS'
ORDER BY entity_name;
