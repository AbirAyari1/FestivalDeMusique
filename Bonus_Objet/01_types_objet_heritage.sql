/* =====================================================================
   FESTIVAL DE MUSIQUE - Bonus objet-relationnel (M2-1)
   Connexion : festival. Prérequis : L1, L2 (et M1.2_04 pour les artistes).
   Ré-exécutable.

   Un type T_PERSONNE (NOT FINAL) et deux sous-types qui en héritent :
     T_SPECTATEUR UNDER T_PERSONNE
     T_ARTISTE    UNDER T_PERSONNE
   Méthodes :
     libelle()        MEMBER, redéfinie (OVERRIDING) dans chaque sous-type
     depense_totale() MEMBER de T_SPECTATEUR : CA confirmé de la personne
   Une table d'objets PERSONNES_OBJ (de type T_PERSONNE) reçoit des
   spectateurs et des artistes ; les requêtes appellent les méthodes,
   avec appel polymorphe, TREAT et IS OF.
   ===================================================================== */

SET SERVEROUTPUT ON;

BEGIN
  FOR o IN (SELECT object_name, object_type FROM user_objects
            WHERE object_name IN ('PERSONNES_OBJ', 'T_SPECTATEUR', 'T_ARTISTE', 'T_PERSONNE')
            ORDER BY CASE object_name WHEN 'PERSONNES_OBJ' THEN 1 WHEN 'T_PERSONNE' THEN 3 ELSE 2 END) LOOP
    EXECUTE IMMEDIATE 'DROP ' || o.object_type || ' ' || o.object_name
                      || CASE o.object_type WHEN 'TABLE' THEN ' PURGE' WHEN 'TYPE' THEN ' FORCE' END;
  END LOOP;
END;
/

CREATE TYPE T_PERSONNE AS OBJECT (
  id_personne NUMBER,
  nom         VARCHAR2(100),
  prenom      VARCHAR2(100),
  MEMBER FUNCTION libelle RETURN VARCHAR2
) NOT FINAL;
/

CREATE TYPE BODY T_PERSONNE AS
  MEMBER FUNCTION libelle RETURN VARCHAR2 IS
  BEGIN
    RETURN prenom || ' ' || UPPER(nom);
  END;
END;
/

CREATE TYPE T_SPECTATEUR UNDER T_PERSONNE (
  id_scene         NUMBER,
  date_inscription DATE,
  OVERRIDING MEMBER FUNCTION libelle RETURN VARCHAR2,
  MEMBER FUNCTION depense_totale RETURN NUMBER
);
/

CREATE TYPE BODY T_SPECTATEUR AS
  OVERRIDING MEMBER FUNCTION libelle RETURN VARCHAR2 IS
  BEGIN
    RETURN 'Spectateur ' || prenom || ' ' || UPPER(nom)
           || ' (scène ' || id_scene || ', inscrit le '
           || TO_CHAR(date_inscription, 'DD/MM/YYYY') || ')';
  END;
  MEMBER FUNCTION depense_totale RETURN NUMBER IS
    v NUMBER;
  BEGIN
    SELECT NVL(SUM(montant), 0) INTO v
    FROM BILLET WHERE id_spectateur = SELF.id_personne AND statut = 'PAYE';
    RETURN v;
  END;
END;
/

CREATE TYPE T_ARTISTE UNDER T_PERSONNE (
  nom_de_scene  VARCHAR2(100),
  genre_musical VARCHAR2(100),
  OVERRIDING MEMBER FUNCTION libelle RETURN VARCHAR2
);
/

CREATE TYPE BODY T_ARTISTE AS
  OVERRIDING MEMBER FUNCTION libelle RETURN VARCHAR2 IS
  BEGIN
    RETURN 'Artiste ' || nom_de_scene || ' (' || genre_musical || ')';
  END;
END;
/

-- Table d'objets : une seule table, des lignes de deux sous-types
CREATE TABLE PERSONNES_OBJ OF T_PERSONNE (
  CONSTRAINT PK_PERSONNES_OBJ PRIMARY KEY (id_personne)
);

-- Les 9 meilleurs clients (Q3 du L2) et les artistes têtes d'affiche
INSERT INTO PERSONNES_OBJ
SELECT T_SPECTATEUR(p.id_personne, p.nom, p.prenom, s.id_scene, s.date_inscription)
FROM PERSONNE p JOIN SPECTATEUR s ON s.id_personne = p.id_personne
WHERE p.id_personne IN (SELECT id_spectateur FROM BILLET WHERE statut = 'PAYE'
                        GROUP BY id_spectateur HAVING SUM(montant) >= 5000);

INSERT INTO PERSONNES_OBJ
SELECT T_ARTISTE(p.id_personne, p.nom, p.prenom, a.nom_de_scene, a.genre_musical)
FROM PERSONNE p JOIN ARTISTE a ON a.id_personne = p.id_personne
WHERE a.genre_musical = 'jazz';
COMMIT;

-- Requête 1 : appel polymorphe. libelle() exécute la version du sous-type
-- réel de chaque ligne ; IS OF donne ce sous-type.
SELECT CASE WHEN VALUE(o) IS OF (T_SPECTATEUR) THEN 'T_SPECTATEUR'
            WHEN VALUE(o) IS OF (T_ARTISTE)    THEN 'T_ARTISTE' END AS sous_type,
       o.libelle() AS libelle
FROM PERSONNES_OBJ o
ORDER BY sous_type, o.id_personne;

-- Requête 2 : méthode propre au sous-type, via TREAT. Doit redonner les
-- montants de Q3 (5 648 € pour le spectateur 7285).
SELECT o.id_personne,
       TREAT(VALUE(o) AS T_SPECTATEUR).libelle()        AS spectateur,
       TREAT(VALUE(o) AS T_SPECTATEUR).depense_totale() AS depense_totale
FROM PERSONNES_OBJ o
WHERE VALUE(o) IS OF (ONLY T_SPECTATEUR)
ORDER BY depense_totale DESC;
