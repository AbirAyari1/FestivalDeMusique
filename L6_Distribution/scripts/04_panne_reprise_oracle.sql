-- ==========================================
-- PARTIE A0 : connexion NORD_USER
-- Autoriser le schéma de secours à copier les concerts Nord
-- (sans ce droit, la partie A échoue : ORA-00942)
-- ==========================================

GRANT SELECT ON concert TO donnees_user;

-- ==========================================
-- PARTIE A : connexion DONNEES_USER
-- Creer une copie statique des concerts Nord
-- ==========================================

CREATE TABLE concert_nord_replique AS
SELECT *
FROM nord_user.concert;

SELECT COUNT(*) AS nb_concerts_repliques
FROM concert_nord_replique;


-- ==========================================
-- PARTIE B : connexion CENTRAL_USER
-- Procedure de lecture avec bascule
-- ==========================================

CREATE OR REPLACE PROCEDURE CONSULTER_CONCERTS_NORD AS
    v_total NUMBER;
BEGIN
    DBMS_OUTPUT.PUT_LINE(
        'Tentative de lecture sur le site Nord...'
    );

    BEGIN
        EXECUTE IMMEDIATE
            'SELECT COUNT(*) FROM nord_user.concert@nord_link'
            INTO v_total;

        DBMS_OUTPUT.PUT_LINE('Site Nord disponible.');
        DBMS_OUTPUT.PUT_LINE('Concerts lus : ' || v_total);

    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE(
                'Site Nord indisponible : ' || SQLERRM
            );
            DBMS_OUTPUT.PUT_LINE('Bascule vers la replique...');

            EXECUTE IMMEDIATE
                'SELECT COUNT(*) FROM donnees_user.concert_nord_replique@donnees_link'
                INTO v_total;

            DBMS_OUTPUT.PUT_LINE('Bascule reussie.');
            DBMS_OUTPUT.PUT_LINE(
                'Concerts lus sur la replique : ' || v_total
            );
    END;
END;
/

-- ==========================================
-- TEST NORMAL : connexion CENTRAL_USER
-- Activer DBMS_OUTPUT dans SQL Developer
-- ==========================================

SET SERVEROUTPUT ON;
EXEC CONSULTER_CONCERTS_NORD;

-- ==========================================
-- SIMULATION DE PANNE : connexion SYSTEM
-- ==========================================

-- ALTER USER nord_user ACCOUNT LOCK;

-- Revenir sur CENTRAL_USER et relancer :
-- EXEC CONSULTER_CONCERTS_NORD;

-- ==========================================
-- RETABLISSEMENT : connexion SYSTEM
-- ==========================================

-- ALTER USER nord_user ACCOUNT UNLOCK;

-- Revenir sur CENTRAL_USER et relancer :
-- EXEC CONSULTER_CONCERTS_NORD;

-- IMPORTANT :
-- La replique est une copie statique CTAS,
-- elle n'est pas synchronisee automatiquement.
