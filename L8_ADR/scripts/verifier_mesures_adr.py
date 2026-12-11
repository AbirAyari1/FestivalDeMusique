"""Vérification automatisée des mesures et de la structure des ADR (L8).

Relit les données et journaux du dépôt (L3, L6, L7) et vérifie par assertion
que chaque chiffre clé cité dans ADR-01, ADR-02 et ADR-03 correspond aux
données réelles du Groupe 04, puis contrôle la présence des 8 rubriques
imposées et des 5 sous-rubriques du volet RGPD dans chaque ADR.
"""

from __future__ import annotations

import collections
import csv
import io
from pathlib import Path
import sys
import zipfile


REPO_ROOT = Path(__file__).resolve().parents[2]
L8_DIR = REPO_ROOT / "L8_ADR"


def verifier_operations_a_plat() -> None:
    zip_path = REPO_ROOT / "L3_Normalisation" / "operations_a_plat.zip"
    assert zip_path.exists(), f"Fichier introuvable : {zip_path}"

    total = 0
    valid = 0
    confirmed = 0
    inter_site = 0
    by_day: collections.Counter[str] = collections.Counter()
    by_hour_peak: collections.Counter[str] = collections.Counter()
    by_min_peak: collections.Counter[str] = collections.Counter()
    by_concert_min_peak: collections.Counter[tuple[str, str]] = collections.Counter()
    groups: dict[str, list[str]] = collections.defaultdict(list)
    billets_in_groups = 0

    with zipfile.ZipFile(zip_path) as zf:
        csv_name = zf.namelist()[0]
        with zf.open(csv_name) as raw:
            reader = csv.DictReader(io.TextIOWrapper(raw, encoding="utf-8-sig"))
            for row in reader:
                total += 1
                if not row.get("id_concert") or not row.get("debut"):
                    continue
                try:
                    montant = float(row["montant"])
                except (TypeError, ValueError):
                    continue
                if montant < 0 or row["date_billet"] > row["debut"]:
                    continue

                valid += 1
                if row["statut"].strip().upper() in ("CONFIRMEE", "PAYE"):
                    confirmed += 1

                if row["id_scene_concert"] != row["id_scene_spectateur"]:
                    inter_site += 1

                day = row["date_billet"][:10]
                by_day[day] += 1
                if day == "2026-03-18":
                    by_hour_peak[row["date_billet"][:13]] += 1
                    by_min_peak[row["date_billet"][:16]] += 1
                    by_concert_min_peak[(row["id_concert"], row["date_billet"][:16])] += 1

                grp = row.get("id_groupe", "").strip()
                if grp:
                    billets_in_groups += 1
                    groups[grp].append(row["id_scene_concert"])

    group_sizes = collections.Counter(len(v) for v in groups.values())
    multi_site_groups = sum(1 for scs in groups.values() if len(set(scs)) >= 2)
    local_ops = valid - inter_site

    assert total == 385_149, f"Total attendu 385149, obtenu {total}"
    assert valid == 384_589, f"Valides attendus 384589, obtenu {valid}"
    assert confirmed == 354_970, f"C3 attendu 354970, obtenu {confirmed}"
    assert by_day.most_common(1)[0] == ("2026-03-18", 15_661), f"C4 inattendu : {by_day.most_common(1)}"
    assert by_day.most_common(2)[1] == ("2026-11-02", 784), f"2e jour inattendu : {by_day.most_common(2)}"
    assert by_hour_peak.most_common(1)[0] == ("2026-03-18 23", 693)
    assert by_min_peak.most_common(1)[0] == ("2026-03-18 12:49", 25)
    assert by_concert_min_peak.most_common(1)[0] == (("82", "2026-03-18 19:30"), 9)
    assert len(groups) == 2_712
    assert billets_in_groups == 8_090
    assert dict(group_sizes) == {2: 924, 3: 910, 4: 878}
    assert multi_site_groups == 1_908
    assert inter_site == 24_053 and local_ops == 360_536
    assert round(local_ops / valid * 100, 2) == 93.75
    assert round(inter_site / valid * 100, 2) == 6.25
    print("[OK] L3 operations_a_plat.zip : C3, C4, C8, pics et localité (93,75 % / 6,25 %) vérifiés.")


def verifier_spectateurs_l6() -> None:
    csv_path = REPO_ROOT / "L6_Distribution" / "spectateurs_festival.csv"
    assert csv_path.exists(), f"Fichier introuvable : {csv_path}"

    with csv_path.open("r", encoding="utf-8-sig", newline="") as f:
        reader = csv.DictReader(f)
        assert reader.fieldnames == ["ID_PERSONNE", "DATE_INSCRIPTION", "ID_SCENE", "SITE"], (
            f"Colonnes inattendues (contrôle minimisation RGPD) : {reader.fieldnames}"
        )
        counts = collections.Counter(row["SITE"] for row in reader)

    assert dict(counts) == {"NORD": 9_993, "SUD": 7_023, "EST": 4_856}
    assert sum(counts.values()) == 21_872
    print("[OK] L6 spectateurs_festival.csv : 21 872 spectateurs (9 993 / 7 023 / 4 856) et minimisation RGPD vérifiés.")


def verifier_concerts_l7() -> None:
    csv_path = REPO_ROOT / "L7_NoSQL" / "concerts.csv"
    assert csv_path.exists(), f"Fichier introuvable : {csv_path}"

    with csv_path.open("r", encoding="utf-8-sig", newline="") as f:
        reader = csv.DictReader(f)
        assert reader.fieldnames == [
            "id_concert",
            "libelle",
            "categorie",
            "id_scene",
            "debut",
            "duree_minutes",
            "capacite",
            "prix_unitaire",
        ], f"Colonnes inattendues : {reader.fieldnames}"
        rows = list(reader)

    by_scene = collections.Counter(r["id_scene"] for r in rows)
    by_cat = collections.Counter(r["categorie"] for r in rows)
    dates = sorted(r["debut"] for r in rows)
    caps = [int(r["capacite"]) for r in rows]

    assert len(rows) == 816
    assert dict(by_scene) == {"2": 375, "3": 250, "4": 191}
    assert dict(by_cat) == {"électro": 185, "classique": 179, "rap": 159, "rock": 148, "jazz": 145}
    assert dates[0] == "2025-01-02 10:30:00" and dates[-1] == "2026-12-31 21:00:00"
    assert min(caps) == 502 and max(caps) == 2_999 and sum(caps) == 1_448_167
    print("[OK] L7 concerts.csv : 816 concerts, 3 scènes, 5 catégories, capacités (1 448 167) et 0 PII spectateur vérifiés.")


def verifier_logs_l6() -> None:
    logs_dir = REPO_ROOT / "L6_Distribution" / "preuves" / "logs"
    checks = {
        "02_fragmentation_oracle.txt": ["375 lignes", "173355 lignes", "9993 lignes", "Total BILLET : 384542"],
        "03_liens_vues_oracle.txt": ["V_CONCERTS : 816 lignes", "V_BILLETS : 384542 lignes", "V_SPECTATEURS : 21872 lignes"],
        "04_panne_reprise_oracle.txt": ["ORA-28000", "CONCERT_NORD_REPLIQUE", "Concerts lus sur la replique : 375"],
        "05_sharding_mongodb.txt": ["Documents importes : 21872", "Documents orphelins : 0", "Migration results : 2 Success"],
    }
    for filename, expected_tokens in checks.items():
        text = (logs_dir / filename).read_text(encoding="utf-8")
        for token in expected_tokens:
            assert token in text, f"Jeton '{token}' absent de {filename}"
    print("[OK] L6 preuves/logs : cohérence complète des fragments Oracle, panne ORA-28000 et sharding MongoDB.")


def verifier_structure_adrs() -> None:
    adr_files = [
        L8_DIR / "ADR-01_forfait_multi_scenes_tout_ou_rien.md",
        L8_DIR / "ADR-02_distribution_fragmentation_sharding.md",
        L8_DIR / "ADR-03_architecture_nosql_catalogue_pic.md",
    ]
    required_sections = [
        "## 1. Contexte",
        "## 2. Options envisagées",
        "## 3. Critères",
        "## 4. Mesures",
        "## 5. Décision",
        "## 6. Conséquences et risques",
        "## 7. Volet RGPD",
        "## 8. Liens",
    ]
    required_rgpd_items = [
        "Données personnelles concernées",
        "Minimisation",
        "Durée de conservation",
        "Droit à l'effacement",
        "Localisation et transferts",
    ]

    for path in adr_files:
        assert path.exists(), f"ADR manquant : {path}"
        content = path.read_text(encoding="utf-8")
        for sec in required_sections:
            assert sec in content, f"Rubrique '{sec}' absente dans {path.name}"
        for item in required_rgpd_items:
            assert item in content, f"Sous-rubrique RGPD '{item}' absente dans {path.name}"
        assert "Seuil" in content and "révision" in content, f"Seuil de révision absent dans {path.name}"
        assert "Contrainte imposée" in content, f"Contrainte imposée absente dans {path.name}"
    print(f"[OK] Structure conforme (8 rubriques + 5 points RGPD + contrainte + seuil de révision) sur {len(adr_files)} ADR.")


def main() -> int:
    verifier_operations_a_plat()
    verifier_spectateurs_l6()
    verifier_concerts_l7()
    verifier_logs_l6()
    verifier_structure_adrs()
    print("\nToutes les vérifications L8 ont réussi.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
