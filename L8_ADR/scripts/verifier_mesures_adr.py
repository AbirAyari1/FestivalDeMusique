"""Contrôle reproductible des mesures et de la structure des ADR (L8).

Ce script vérifie, sans dépendance externe (bibliothèque standard uniquement),
trois éléments sur le dépôt du Groupe 04 :
  1. Recalcul des indicateurs métier à partir des données sources commitées
     (`L3_Normalisation/operations_a_plat.zip`, `L6_Distribution/spectateurs_festival.csv`,
     `L7_NoSQL/concerts.csv`) selon les définitions du sujet (C1, C3, C4, C8, pics,
     taux de localité et minimisation des colonnes RGPD).
  2. Cohérence des journaux d'exécution L6 (`L6_Distribution/preuves/logs/*.txt`).
  3. Conformité structurelle et cohérence chiffrée des trois fiches ADR de `L8_ADR/`
     (8 rubriques du modèle, 5 sous-rubriques RGPD, contrainte, seuil de révision et
     présence des valeurs vérifiées dans le texte de chaque ADR).

Utilisation :
    python L8_ADR/scripts/verifier_mesures_adr.py
"""

from __future__ import annotations

import collections
import csv
from dataclasses import dataclass
import io
from pathlib import Path
import sys
import zipfile


REPO_ROOT = Path(__file__).resolve().parents[2]
L8_DIR = REPO_ROOT / "L8_ADR"

# --- Valeurs de référence issues de L2 (M1.2_03_Controle.sql), L3, L6 et L7 ---

PEAK_DAY = "2026-03-18"
VALID_CONFIRMED_STATUSES = frozenset({"CONFIRMEE", "PAYE"})

EXPECTED_OPERATIONS_TOTAL = 385_149       # Lignes brutes de billets.csv / operations_a_plat.csv
EXPECTED_OPERATIONS_VALID = 384_589       # Total - C2 (560 non valides)
EXPECTED_C3_CONFIRMED = 354_970           # C3 : opérations valides confirmées
EXPECTED_C4_PEAK = (PEAK_DAY, 15_661)     # C4 : jour le plus chargé (mise en vente)
EXPECTED_SECOND_DAY = ("2026-11-02", 784) # Q10 : 2e jour le plus chargé (ratio 20x)
EXPECTED_PEAK_HOUR = ("2026-03-18 23", 693)
EXPECTED_PEAK_MINUTE = ("2026-03-18 12:49", 25)
EXPECTED_PEAK_CONCERT_MINUTE = (("82", "2026-03-18 19:30"), 9)
EXPECTED_GROUP_COUNT = 2_712              # Total des opérations groupées valides
EXPECTED_GROUP_BILLETS = 8_090
EXPECTED_GROUP_SIZES = {2: 924, 3: 910, 4: 878}
EXPECTED_C8_MULTI_SITE_GROUPS = 1_908     # C8 : forfaits engageant >= 2 sites
EXPECTED_LOCAL_OPS = 360_536              # 93,75 % des opérations valides
EXPECTED_INTER_SITE_OPS = 24_053          # 6,25 % des opérations valides

# Colonnes autorisées dans les exports NoSQL (contrôle de minimisation RGPD)
EXPECTED_L6_SPECTATEUR_COLUMNS = ["ID_PERSONNE", "DATE_INSCRIPTION", "ID_SCENE", "SITE"]
EXPECTED_L6_SPECTATEURS_BY_SITE = {"NORD": 9_993, "SUD": 7_023, "EST": 4_856}

EXPECTED_L7_CONCERT_COLUMNS = [
    "id_concert",
    "libelle",
    "categorie",
    "id_scene",
    "debut",
    "duree_minutes",
    "capacite",
    "prix_unitaire",
]
EXPECTED_L7_CONCERTS_BY_SCENE = {"2": 375, "3": 250, "4": 191}
EXPECTED_L7_CONCERTS_BY_CATEGORY = {
    "électro": 185,
    "classique": 179,
    "rap": 159,
    "rock": 148,
    "jazz": 145,
}
EXPECTED_L7_DATE_BOUNDS = ("2025-01-02 10:30:00", "2026-12-31 21:00:00")
EXPECTED_L7_CAPACITY_STATS = (502, 2_999, 1_448_167)  # (min, max, somme)

REQUIRED_ADR_SECTIONS = (
    "## 1. Contexte",
    "## 2. Options envisagées",
    "## 3. Critères",
    "## 4. Mesures",
    "## 5. Décision",
    "## 6. Conséquences et risques",
    "## 7. Volet RGPD",
    "## 8. Liens",
)

REQUIRED_RGPD_ITEMS = (
    "Données personnelles concernées",
    "Minimisation",
    "Durée de conservation",
    "Droit à l'effacement",
    "Localisation et transferts",
)

# Chiffres clés devant figurer explicitement dans chaque fiche ADR (anti-dérive doc/données)
REQUIRED_ADR_FIGURES: dict[str, tuple[str, ...]] = {
    "ADR-01_forfait_multi_scenes_tout_ou_rien.md": (
        "384 589",
        "354 970",
        "15 661",
        "1 908",
        "693",
        "396",
        "ORA-20002",
        "ORA-28000",
    ),
    "ADR-02_distribution_fragmentation_sharding.md": (
        "9 993",
        "7 023",
        "4 856",
        "21 872",
        "384 542",
        "93,75 %",
        "6,25 %",
        "ORA-28000",
    ),
    "ADR-03_architecture_nosql_catalogue_pic.md": (
        "816",
        "1 448 167",
        "191",
        "145",
        "15 661",
        "2025-01-02 10:30:00",
    ),
}


@dataclass(frozen=True)
class VerificationFailure:
    """Représente un écart détecté lors d'un contrôle."""

    scope: str
    message: str


class Verifier:
    """Collecteur d'assertions explicites, indépendant de l'option Python `-O`."""

    def __init__(self) -> None:
        self.failures: list[VerificationFailure] = []

    def expect_true(self, condition: bool, scope: str, message: str) -> None:
        """Enregistre un échec si `condition` est fausse."""
        if not condition:
            self.failures.append(VerificationFailure(scope=scope, message=message))

    def expect_equal(self, actual: object, expected: object, scope: str, label: str) -> None:
        """Vérifie l'égalité exacte entre une valeur calculée et la référence."""
        if actual != expected:
            self.failures.append(
                VerificationFailure(
                    scope=scope,
                    message=f"{label} : attendu {expected!r}, obtenu {actual!r}",
                )
            )


def _is_valid_operation(row: dict[str, str]) -> bool:
    """Applique la définition du sujet pour une opération valide.

    Une opération est valide si sa ressource existe (`id_concert` et `debut`
    renseignés), si son montant est numérique positif ou nul, et si sa date
    d'achat est antérieure ou égale au début du concert (format ISO comparable
    lexicographiquement).
    """
    if not row.get("id_concert") or not row.get("debut"):
        return False
    try:
        montant = float(row["montant"])
    except (TypeError, ValueError):
        return False
    return montant >= 0 and row["date_billet"] <= row["debut"]


def _report_step(v: Verifier, failures_before: int, label: str) -> None:
    """Affiche le statut [OK] ou [ECHEC] d'une étape de contrôle."""
    delta = len(v.failures) - failures_before
    if delta == 0:
        print(f"[OK]    {label}")
    else:
        print(f"[ECHEC] {label} ({delta} écart(s))", file=sys.stderr)


def verifier_operations_a_plat(v: Verifier) -> None:
    """Recalcule C3, C4, C8, les pics et la localité depuis `operations_a_plat.zip`."""
    before = len(v.failures)
    scope = "L3/operations_a_plat.zip"
    zip_path = REPO_ROOT / "L3_Normalisation" / "operations_a_plat.zip"
    v.expect_true(zip_path.exists(), scope, f"Fichier introuvable : {zip_path}")
    if not zip_path.exists():
        _report_step(v, before, "L3 operations_a_plat.zip")
        return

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
                if not _is_valid_operation(row):
                    continue

                valid += 1
                if row["statut"].strip().upper() in VALID_CONFIRMED_STATUSES:
                    confirmed += 1

                if row["id_scene_concert"] != row["id_scene_spectateur"]:
                    inter_site += 1

                day = row["date_billet"][:10]
                by_day[day] += 1
                if day == PEAK_DAY:
                    by_hour_peak[row["date_billet"][:13]] += 1
                    by_min_peak[row["date_billet"][:16]] += 1
                    by_concert_min_peak[(row["id_concert"], row["date_billet"][:16])] += 1

                group_id = row.get("id_groupe", "").strip()
                if group_id:
                    billets_in_groups += 1
                    groups[group_id].append(row["id_scene_concert"])

    group_sizes = dict(collections.Counter(len(scenes) for scenes in groups.values()))
    multi_site_groups = sum(1 for scenes in groups.values() if len(set(scenes)) >= 2)
    local_ops = valid - inter_site

    v.expect_equal(total, EXPECTED_OPERATIONS_TOTAL, scope, "Nombre total de lignes")
    v.expect_equal(valid, EXPECTED_OPERATIONS_VALID, scope, "Opérations valides")
    v.expect_equal(confirmed, EXPECTED_C3_CONFIRMED, scope, "C3 (confirmées)")
    v.expect_equal(by_day.most_common(1)[0], EXPECTED_C4_PEAK, scope, "C4 (pic journalier)")
    v.expect_equal(by_day.most_common(2)[1], EXPECTED_SECOND_DAY, scope, "2e jour chargé")
    v.expect_equal(by_hour_peak.most_common(1)[0], EXPECTED_PEAK_HOUR, scope, "Pic horaire")
    v.expect_equal(by_min_peak.most_common(1)[0], EXPECTED_PEAK_MINUTE, scope, "Pic par minute")
    v.expect_equal(
        by_concert_min_peak.most_common(1)[0],
        EXPECTED_PEAK_CONCERT_MINUTE,
        scope,
        "Pic par minute sur un concert",
    )
    v.expect_equal(len(groups), EXPECTED_GROUP_COUNT, scope, "Nombre de groupes valides")
    v.expect_equal(billets_in_groups, EXPECTED_GROUP_BILLETS, scope, "Billets dans des groupes")
    v.expect_equal(group_sizes, EXPECTED_GROUP_SIZES, scope, "Tailles des groupes")
    v.expect_equal(multi_site_groups, EXPECTED_C8_MULTI_SITE_GROUPS, scope, "C8 (forfaits multi-sites)")
    v.expect_equal(local_ops, EXPECTED_LOCAL_OPS, scope, "Opérations locales")
    v.expect_equal(inter_site, EXPECTED_INTER_SITE_OPS, scope, "Opérations inter-sites")
    v.expect_equal(round(local_ops / valid * 100, 2), 93.75, scope, "Part locale (%)")
    v.expect_equal(round(inter_site / valid * 100, 2), 6.25, scope, "Part inter-sites (%)")
    _report_step(v, before, "L3 operations_a_plat.zip : C3, C4, C8, pics et localité (93,75 % / 6,25 %)")


def verifier_spectateurs_l6(v: Verifier) -> None:
    """Vérifie le comptage par site et la minimisation RGPD de `spectateurs_festival.csv`."""
    before = len(v.failures)
    scope = "L6/spectateurs_festival.csv"
    csv_path = REPO_ROOT / "L6_Distribution" / "spectateurs_festival.csv"
    v.expect_true(csv_path.exists(), scope, f"Fichier introuvable : {csv_path}")
    if not csv_path.exists():
        _report_step(v, before, "L6 spectateurs_festival.csv")
        return

    with csv_path.open("r", encoding="utf-8-sig", newline="") as f:
        reader = csv.DictReader(f)
        v.expect_equal(
            reader.fieldnames,
            EXPECTED_L6_SPECTATEUR_COLUMNS,
            scope,
            "Colonnes exportées (minimisation RGPD)",
        )
        counts = dict(collections.Counter(row["SITE"] for row in reader))

    v.expect_equal(counts, EXPECTED_L6_SPECTATEURS_BY_SITE, scope, "Répartition par site")
    v.expect_equal(sum(counts.values()), 21_872, scope, "Total spectateurs (C1)")
    _report_step(v, before, "L6 spectateurs_festival.csv : 21 872 spectateurs et minimisation RGPD")


def verifier_concerts_l7(v: Verifier) -> None:
    """Vérifie les volumes, bornes et colonnes de `L7_NoSQL/concerts.csv`."""
    before = len(v.failures)
    scope = "L7/concerts.csv"
    csv_path = REPO_ROOT / "L7_NoSQL" / "concerts.csv"
    v.expect_true(csv_path.exists(), scope, f"Fichier introuvable : {csv_path}")
    if not csv_path.exists():
        _report_step(v, before, "L7 concerts.csv")
        return

    with csv_path.open("r", encoding="utf-8-sig", newline="") as f:
        reader = csv.DictReader(f)
        v.expect_equal(reader.fieldnames, EXPECTED_L7_CONCERT_COLUMNS, scope, "Colonnes concerts.csv")
        rows = list(reader)

    by_scene = dict(collections.Counter(r["id_scene"] for r in rows))
    by_cat = dict(collections.Counter(r["categorie"] for r in rows))
    dates = sorted(r["debut"] for r in rows)
    caps = [int(r["capacite"]) for r in rows]

    v.expect_equal(len(rows), 816, scope, "Nombre total de concerts")
    v.expect_equal(by_scene, EXPECTED_L7_CONCERTS_BY_SCENE, scope, "Concerts par scène")
    v.expect_equal(by_cat, EXPECTED_L7_CONCERTS_BY_CATEGORY, scope, "Concerts par catégorie")
    v.expect_equal((dates[0], dates[-1]), EXPECTED_L7_DATE_BOUNDS, scope, "Bornes chronologiques")
    v.expect_equal((min(caps), max(caps), sum(caps)), EXPECTED_L7_CAPACITY_STATS, scope, "Capacités")
    _report_step(v, before, "L7 concerts.csv : 816 concerts, 3 scènes, 5 catégories, 1 448 167 places")


def verifier_logs_l6(v: Verifier) -> None:
    """Vérifie la présence des résultats attendus dans les journaux L6."""
    before = len(v.failures)
    logs_dir = REPO_ROOT / "L6_Distribution" / "preuves" / "logs"
    expected_tokens_by_log: dict[str, tuple[str, ...]] = {
        "02_fragmentation_oracle.txt": (
            "375 lignes",
            "173355 lignes",
            "9993 lignes",
            "Total BILLET : 384542",
        ),
        "03_liens_vues_oracle.txt": (
            "V_CONCERTS : 816 lignes",
            "V_BILLETS : 384542 lignes",
            "V_SPECTATEURS : 21872 lignes",
        ),
        "04_panne_reprise_oracle.txt": (
            "ORA-28000",
            "CONCERT_NORD_REPLIQUE",
            "Concerts lus sur la replique : 375",
        ),
        "05_sharding_mongodb.txt": (
            "Documents importes : 21872",
            "Documents orphelins : 0",
            "Migration results : 2 Success",
        ),
    }

    for filename, tokens in expected_tokens_by_log.items():
        log_path = logs_dir / filename
        scope = f"L6/logs/{filename}"
        v.expect_true(log_path.exists(), scope, f"Journal introuvable : {log_path}")
        if not log_path.exists():
            continue
        text = log_path.read_text(encoding="utf-8")
        for token in tokens:
            v.expect_true(token in text, scope, f"Jeton attendu absent : {token!r}")
    _report_step(v, before, "L6 preuves/logs : fragmentation Oracle, panne ORA-28000 et sharding MongoDB")


def verifier_adrs(v: Verifier) -> None:
    """Contrôle la structure (8 rubriques + 5 points RGPD) et les chiffres cités des 3 ADR."""
    before = len(v.failures)
    for filename, required_figures in REQUIRED_ADR_FIGURES.items():
        path = L8_DIR / filename
        scope = f"L8/{filename}"
        v.expect_true(path.exists(), scope, f"ADR introuvable : {path}")
        if not path.exists():
            continue

        content = path.read_text(encoding="utf-8")
        for section in REQUIRED_ADR_SECTIONS:
            v.expect_true(section in content, scope, f"Rubrique absente : {section}")
        for rgpd_item in REQUIRED_RGPD_ITEMS:
            v.expect_true(rgpd_item in content, scope, f"Sous-rubrique RGPD absente : {rgpd_item}")
        v.expect_true(
            "Seuil" in content and "révision" in content,
            scope,
            "Seuil de révision absent",
        )
        v.expect_true("Contrainte imposée" in content, scope, "Mention de la contrainte imposée absente")

        for figure in required_figures:
            v.expect_true(
                figure in content,
                scope,
                f"Valeur mesurée non retrouvée dans l'ADR : {figure!r}",
            )
    _report_step(v, before, f"L8_ADR : structure et cohérence chiffrée vérifiées sur {len(REQUIRED_ADR_FIGURES)} ADR")


def main() -> int:
    """Point d'entrée CLI : exécute tous les contrôles et retourne 0 si tout passe, 1 sinon."""
    verifier = Verifier()
    verifier_operations_a_plat(verifier)
    verifier_spectateurs_l6(verifier)
    verifier_concerts_l7(verifier)
    verifier_logs_l6(verifier)
    verifier_adrs(verifier)

    if verifier.failures:
        print(f"\n[ECHEC] {len(verifier.failures)} anomalie(s) détectée(s) :", file=sys.stderr)
        for failure in verifier.failures:
            print(f"  - [{failure.scope}] {failure.message}", file=sys.stderr)
        return 1

    print("\nToutes les vérifications L8 ont réussi.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
