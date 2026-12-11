-- 1. Liens vers les sites regionaux
CREATE DATABASE LINK nord_link
CONNECT TO nord_user IDENTIFIED BY nord_pass
USING '//localhost:1521/FREEPDB1';

CREATE DATABASE LINK sud_link
CONNECT TO sud_user IDENTIFIED BY sud_pass
USING '//localhost:1521/FREEPDB1';

CREATE DATABASE LINK est_link
CONNECT TO est_user IDENTIFIED BY est_pass
USING '//localhost:1521/FREEPDB1';

CREATE DATABASE LINK donnees_link
CONNECT TO donnees_user IDENTIFIED BY donnees_pass
USING '//localhost:1521/FREEPDB1';

-- 2. Vue globale des concerts
CREATE OR REPLACE VIEW V_CONCERTS AS
SELECT * FROM nord_user.concert@nord_link
UNION ALL
SELECT * FROM sud_user.concert@sud_link
UNION ALL
SELECT * FROM est_user.concert@est_link;

-- 3. Vue globale des billets
CREATE OR REPLACE VIEW V_BILLETS AS
SELECT * FROM nord_user.billet@nord_link
UNION ALL
SELECT * FROM sud_user.billet@sud_link
UNION ALL
SELECT * FROM est_user.billet@est_link;

-- 4. Vue globale des spectateurs
CREATE OR REPLACE VIEW V_SPECTATEURS AS
SELECT * FROM nord_user.spectateur@nord_link
UNION ALL
SELECT * FROM sud_user.spectateur@sud_link
UNION ALL
SELECT * FROM est_user.spectateur@est_link;

-- 5. Verification des volumes
SELECT COUNT(*) AS nb_concerts FROM V_CONCERTS;
SELECT COUNT(*) AS nb_billets FROM V_BILLETS;
SELECT COUNT(*) AS nb_spectateurs FROM V_SPECTATEURS;
