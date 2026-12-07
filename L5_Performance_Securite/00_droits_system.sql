-- ============================================================
-- L5 - Droits supplémentaires pour l'utilisateur festival
-- A lancer une seule fois en SYSTEM, avant 01_performance.sql
-- ============================================================

-- pour lire les vues V$ (sinon DBMS_XPLAN.DISPLAY_CURSOR ne marche pas)
GRANT SELECT_CATALOG_ROLE TO festival;

-- pour la vue matérialisée + la réécriture de requêtes
GRANT CREATE MATERIALIZED VIEW TO festival;
GRANT QUERY REWRITE TO festival;

-- vérif
SELECT privilege FROM dba_sys_privs  WHERE grantee = 'FESTIVAL'
UNION ALL
SELECT granted_role FROM dba_role_privs WHERE grantee = 'FESTIVAL'
ORDER BY 1;
