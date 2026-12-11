-- ============================================================
-- L1 - 00 · création du schéma festival (connexion SYSTEM, PDB FREEPDB1)
-- À lancer une fois sur un kit neuf, avant 01_creation_tables.sql.
-- ============================================================
CREATE USER festival IDENTIFIED BY festival QUOTA UNLIMITED ON users;
GRANT DB_DEVELOPER_ROLE, CREATE SESSION, CREATE TABLE, CREATE VIEW,
      CREATE PROCEDURE, CREATE TRIGGER, CREATE SEQUENCE, CREATE TYPE
  TO festival;
