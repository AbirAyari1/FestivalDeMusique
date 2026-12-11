import oracledb,threading,time
dsn="localhost/FREEPDB1"
A=oracledb.connect(user="festival",password="festival",dsn=dsn)
B=oracledb.connect(user="festival",password="festival",dsn=dsn)
a=A.cursor(); b=B.cursor()
def run(c,sql): c.execute(sql)
# create test data like A0
for s in ["DELETE FROM BILLET WHERE id_concert IN (900001,900002) OR id_spectateur IN (900001,900002)",
 "DELETE FROM JOUER WHERE id_concert IN (900001,900002)","DELETE FROM CONCERT WHERE id_concert IN (900001,900002)",
 "DELETE FROM SPECTATEUR WHERE id_personne IN (900001,900002)","DELETE FROM PERSONNE WHERE id_personne IN (900001,900002)",
 "INSERT INTO PERSONNE (id_personne,nom,prenom) VALUES (900001,'Test','Session A')",
 "INSERT INTO PERSONNE (id_personne,nom,prenom) VALUES (900002,'Test','Session B')",
 "INSERT INTO SPECTATEUR (id_personne,email,telephone,date_inscription,id_scene) VALUES (900001,'session.a@test.fr',NULL,DATE '2026-01-01',2)",
 "INSERT INTO SPECTATEUR (id_personne,email,telephone,date_inscription,id_scene) VALUES (900002,'session.b@test.fr',NULL,DATE '2026-01-01',3)",
 "INSERT INTO CONCERT (id_concert,libelle,categorie,debut,duree_minutes,capacite,prix_unitaire,id_scene) VALUES (900001,'Concert test L4 Nord','rock',TIMESTAMP '2027-06-20 20:00:00',120,10,50,2)",
 "INSERT INTO CONCERT (id_concert,libelle,categorie,debut,duree_minutes,capacite,prix_unitaire,id_scene) VALUES (900002,'Concert test L4 Sud','jazz',TIMESTAMP '2027-06-21 20:00:00',90,5,40,3)"]:
    a.execute(s)
A.commit()
buy=lambda proc,sp: f"DECLARE v NUMBER; BEGIN PKG_FORFAIT.{proc}({sp}, T_FORFAIT(T_LIGNE_FORFAIT(900001,6)), v); END;"
rest=lambda c: c.execute("SELECT PKG_FORFAIT.places_restantes(900001) FROM dual").fetchone()[0]
print("PARTIE 1 (sans verrou)")
a.execute(buy('acheter_forfait_sans_verrou',900001)); print(" A1 achat 6 places OK (non validé)")
print(" B1 places restantes vues par B :",rest(b))
b.execute(buy('acheter_forfait_sans_verrou',900002)); print(" B1 achat 6 places OK")
A.commit(); B.commit()
print(" A3 constat :",a.execute("SELECT c.capacite, SUM(b.nb_places) FROM CONCERT c JOIN BILLET b ON b.id_concert=c.id_concert AND b.statut='PAYE' WHERE c.id_concert=900001 GROUP BY c.capacite").fetchone(), "(capacité, places payées)")
a.execute("DELETE FROM BILLET WHERE id_concert IN (900001,900002)"); A.commit()
print("PARTIE 2 (avec verrou)")
a.execute(buy('acheter_forfait',900001)); print(" A5 achat 6 places OK (non validé, CONCERT 900001 verrouillé)")
res={}
def tB():
    t=time.time()
    try: b.execute(buy('acheter_forfait',900002)); res['b']='accepté'
    except oracledb.DatabaseError as e: res['b']=str(e).split('\n')[0]
    res['t']=time.time()-t
th=threading.Thread(target=tB); th.start(); time.sleep(3)
C=oracledb.connect(user="system",password="Systeme1",dsn=dsn)
print(" A6 sessions bloquées :",C.cursor().execute("SELECT sid,event,blocking_session FROM v$session WHERE username='FESTIVAL' AND blocking_session IS NOT NULL").fetchall())
A.commit(); th.join(); B.rollback()
print(f" B3 résultat après {res['t']:.1f} s d'attente : {res['b']}")
print(" A8 constat :",a.execute("SELECT c.capacite, SUM(b.nb_places), PKG_FORFAIT.places_restantes(900001) FROM CONCERT c JOIN BILLET b ON b.id_concert=c.id_concert AND b.statut='PAYE' WHERE c.id_concert=900001 GROUP BY c.capacite").fetchone(),"(capacité, payées, restantes)")
for s in ["DELETE FROM BILLET WHERE id_concert IN (900001,900002) OR id_spectateur IN (900001,900002)","DELETE FROM JOUER WHERE id_concert IN (900001,900002)","DELETE FROM CONCERT WHERE id_concert IN (900001,900002)","DELETE FROM SPECTATEUR WHERE id_personne IN (900001,900002)","DELETE FROM PERSONNE WHERE id_personne IN (900001,900002)"]: a.execute(s)
A.commit()
