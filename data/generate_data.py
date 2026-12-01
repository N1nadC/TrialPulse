#!/usr/bin/env python3
"""TrialPulse Phase 7 - deterministic synthetic data generator.

Generates fully fictional CSV files for the TrialPulse Salesforce data model
(Trial__c, Site__c, Investigator__c, Site_Investigator__c, Participant__c,
Protocol_Deviation__c).  It never connects to Salesforce, never deploys, and
never asks for credentials; it only writes local CSV files.

Usage (run from the repository root)::

    python data/generate_data.py --profile small  --seed 42 --as-of 2026-12-01
    python data/generate_data.py --profile volume --seed 42 --as-of 2026-12-01

Output goes to ``data/<profile>/``.  Files are numbered in LOAD ORDER:

    01_trials_cap_disabled.csv        Trial upsert, Enforce_Enrollment_Cap__c = false
    02_sites_pass1_selected.csv       Site upsert, pass 1 (status Selected, no activation date)
    03_investigators.csv              Investigator upsert
    04_site_investigators.csv         Site_Investigator upsert (one Principal per site)
    05_sites_pass2_activation.csv     Site upsert, pass 2 (Status Activated + Activation_Date__c)
    06_participants.csv               Participant upsert, sorted by site
    07_protocol_deviations.csv        Protocol_Deviation upsert
    08_trials_cap_restored.csv        Trial upsert, Enforce_Enrollment_Cap__c = true

Reference files (NOT for loading) go to ``data/<profile>/reference/``:
manifest.json (counts, SHA-256 of every CSV, planted-scenario IDs) and
expected_site_counts.csv (post-load check targets).

Design notes
------------
* Salesforce metadata is the source of truth for API names, picklists, lengths
  and validation rules.  Where the blueprint and metadata differ, the metadata
  wins (see the conflict list in the delivery notes).
* System-managed fields are never written: Name on auto-number objects
  (Participant, Protocol Deviation), Counts_Toward_Enrollment__c (Apex-derived,
  Apex not yet built), roll-ups (Screened_Count__c, Enrolled_Count__c,
  PI_Count__c), the Enrollment_Pct__c formula, and the batch-written risk fields
  (Risk_Status__c, Expected_Enrolled__c, Risk_Evaluated_On__c).
* Pace is steered through each site's Enrollment_Target__c and activation date.
  The risk arithmetic in ``_mirror_risk`` exists ONLY to prove the planted
  scenarios before files are written and to emit reference check values; it
  writes nothing to any Salesforce field.
* Identical (profile, seed, as-of) inputs give byte-identical CSV files.  Each
  entity type draws from its own seeded random stream, no wall-clock time or
  hash-randomised ordering is used, and CSV output uses LF line endings.
* Everything is validated before any file is written; a failed check aborts
  with exit code 1 and writes nothing.
"""

from __future__ import annotations

import argparse
import csv
import hashlib
import json
import random
import sys
from collections import Counter, defaultdict
from dataclasses import dataclass, field
from datetime import date, timedelta
from decimal import ROUND_HALF_UP, Decimal
from fractions import Fraction
from pathlib import Path
from typing import Any

GENERATOR_VERSION = "1.0.0"

# --------------------------------------------------------------------------- #
# Profiles                                                                    #
# --------------------------------------------------------------------------- #


@dataclass(frozen=True)
class Profile:
    name: str
    trials: int
    sites: int
    investigators: int
    site_investigator_links: int
    participants: int
    deviations: int
    boundary_site_participants: int  # must make enrolled count a multiple of 7
    zero_site_status_counts: tuple[tuple[str, int], ...]
    planted_deviation_count: int


PROFILES: dict[str, Profile] = {
    "small": Profile(
        name="small",
        trials=2,
        sites=10,
        investigators=12,
        site_investigator_links=14,
        participants=300,
        deviations=20,
        boundary_site_participants=50,
        zero_site_status_counts=(("Screening", 4), ("Screen Failed", 2)),
        planted_deviation_count=8,
    ),
    "volume": Profile(
        name="volume",
        trials=11,
        sites=500,
        investigators=120,
        site_investigator_links=620,
        participants=50_000,
        deviations=5_000,
        boundary_site_participants=100,
        zero_site_status_counts=(("Screening", 5), ("Screen Failed", 3)),
        planted_deviation_count=150,
    ),
}

# --------------------------------------------------------------------------- #
# Metadata-derived constants (source: force-app metadata + field dictionary)  #
# --------------------------------------------------------------------------- #

# Participant status mix, in percent (sums to 100).
STATUS_MIX: tuple[tuple[str, int], ...] = (
    ("Screening", 8),
    ("Enrolled", 40),
    ("Screen Failed", 22),
    ("Withdrawn", 8),
    ("Completed", 22),
)
# Statuses that the (not yet built) Apex logic will count toward enrollment.
# Used only to compute expected values and to keep trial targets above the cap.
SLOT_STATUSES = frozenset({"Enrolled", "Withdrawn", "Completed"})

PICKLISTS: dict[str, tuple[str, ...]] = {
    "Trial__c.Status__c": ("Planned", "Recruiting", "Active - Not Recruiting", "Completed", "Terminated"),
    "Trial__c.Phase__c": ("Phase I", "Phase II", "Phase III", "Phase IV", "Not Applicable"),
    "Site__c.Status__c": ("Identified", "Selected", "Activated", "Closed"),
    "Site_Investigator__c.Role__c": ("Principal", "Sub-Investigator"),
    "Participant__c.Status__c": ("Screening", "Enrolled", "Screen Failed", "Withdrawn", "Completed"),
    "Participant__c.Screen_Fail_Reason__c": (
        "Inclusion criteria not met",
        "Exclusion criteria met",
        "Abnormal lab result",
        "Withdrew consent",
        "Unable to follow visit schedule",
        "Other",
    ),
    "Participant__c.Age_Band__c": ("18-29", "30-44", "45-59", "60-74", "75+"),
    "Protocol_Deviation__c.Severity__c": ("Minor", "Major", "Critical"),
    "Protocol_Deviation__c.Status__c": ("Open", "Under Review", "Closed"),
    "Protocol_Deviation__c.Category__c": (
        "Informed Consent",
        "Eligibility",
        "Safety",
        "Protocol Compliance",
        "Data Quality",
        "Other",
    ),
    "Protocol_Deviation__c.Approval_Status__c": ("Not Required", "Pending", "Approved", "Rejected"),
}

# Risk_Config.Default custom metadata (mirrored for validation only).
RISK_THRESHOLD_PCT = 70
RISK_MIN_DAYS_ACTIVE = 14

# Planted-scenario parameters.
BEHIND_PACE_FRACTION = Fraction(1, 10)  # ~10% of all sites At Risk (zero-enrollment site included)
NEAR_CAP_RATIO = Fraction(98, 100)
BOUNDARY_WINDOW_REMAINING_DAYS = 150  # boundary site: days active == days remaining (ratio 1/2)

# --------------------------------------------------------------------------- #
# CSV layout: (table key, file name, headers, Salesforce object)              #
# Header names are exact field API names / relationship upsert columns.       #
# --------------------------------------------------------------------------- #

TRIAL_HEADERS = [
    "Protocol_Number__c", "Name", "Status__c", "Phase__c", "Sponsor_Name__c",
    "Target_Enrollment__c", "Enrollment_Start_Date__c", "Enrollment_End_Date__c",
    "Enrollment_Window_days__c", "Enforce_Enrollment_Cap__c",
]
TRIAL_CAP_RESTORE_HEADERS = ["Protocol_Number__c", "Enforce_Enrollment_Cap__c"]
SITE_PASS1_HEADERS = [
    "Site_Code__c", "Name", "Trial__r.Protocol_Number__c", "Status__c",
    "City__c", "Country__c", "Enrollment_Target__c",
]
SITE_PASS2_HEADERS = ["Site_Code__c", "Status__c", "Activation_Date__c"]
INVESTIGATOR_HEADERS = ["Investigator_Code__c", "Name", "Specialty__c", "Email__c", "Active__c"]
SITE_INVESTIGATOR_HEADERS = [
    "External_Id__c", "Name", "Site__r.Site_Code__c",
    "Investigator__r.Investigator_Code__c", "Role__c",
]
PARTICIPANT_HEADERS = [
    "External_Id__c", "Participant_ID__c", "Site__r.Site_Code__c", "Status__c",
    "Screening_Date__c", "Consent_Date__c", "Consent_Obtained__c",
    "Enrollment_Date__c", "Screen_Fail_Reason__c", "Age_Band__c",
]
DEVIATION_HEADERS = [
    "External_Id__c", "Site__r.Site_Code__c", "Participant__r.External_Id__c",
    "Severity__c", "Status__c", "Category__c", "Approval_Status__c",
    "Date_Identified__c", "Description__c",
]

FILE_SPECS: list[tuple[str, str, list[str], str]] = [
    ("trials", "01_trials_cap_disabled.csv", TRIAL_HEADERS, "Trial__c"),
    ("sites_pass1", "02_sites_pass1_selected.csv", SITE_PASS1_HEADERS, "Site__c"),
    ("investigators", "03_investigators.csv", INVESTIGATOR_HEADERS, "Investigator__c"),
    ("site_investigators", "04_site_investigators.csv", SITE_INVESTIGATOR_HEADERS, "Site_Investigator__c"),
    ("sites_pass2", "05_sites_pass2_activation.csv", SITE_PASS2_HEADERS, "Site__c"),
    ("participants", "06_participants.csv", PARTICIPANT_HEADERS, "Participant__c"),
    ("deviations", "07_protocol_deviations.csv", DEVIATION_HEADERS, "Protocol_Deviation__c"),
    ("trials_cap_restore", "08_trials_cap_restored.csv", TRIAL_CAP_RESTORE_HEADERS, "Trial__c"),
]

# Fields that must never appear in a load file (formula, roll-up, auto-number,
# Apex-derived, batch-written, record IDs, owner/audit fields).
FORBIDDEN_COLUMNS: dict[str, frozenset[str]] = {
    "Trial__c": frozenset({"Id", "OwnerId", "CreatedDate", "CreatedById", "LastModifiedDate"}),
    "Site__c": frozenset({
        "Id", "OwnerId", "Screened_Count__c", "Enrolled_Count__c", "PI_Count__c",
        "Enrollment_Pct__c", "Risk_Status__c", "Expected_Enrolled__c", "Risk_Evaluated_On__c",
        "Assigned_Monitor__c",
    }),
    "Investigator__c": frozenset({"Id", "OwnerId"}),
    "Site_Investigator__c": frozenset({"Id", "OwnerId"}),
    "Participant__c": frozenset({"Id", "OwnerId", "Name", "Counts_Toward_Enrollment__c"}),
    "Protocol_Deviation__c": frozenset({"Id", "OwnerId", "Name"}),
}

# Required fields (metadata required=true, plus Name on text-Name objects).
REQUIRED_COLUMNS: dict[str, tuple[str, ...]] = {
    "trials": ("Protocol_Number__c", "Name", "Target_Enrollment__c", "Enrollment_Start_Date__c",
               "Enrollment_End_Date__c", "Enrollment_Window_days__c"),
    "sites_pass1": ("Site_Code__c", "Name", "Trial__r.Protocol_Number__c", "Status__c", "Enrollment_Target__c"),
    "investigators": ("Investigator_Code__c", "Name"),
    "site_investigators": ("Name", "Site__r.Site_Code__c", "Investigator__r.Investigator_Code__c", "Role__c"),
    "sites_pass2": ("Site_Code__c", "Status__c", "Activation_Date__c"),
    "participants": ("Participant_ID__c", "Site__r.Site_Code__c", "Status__c", "Screening_Date__c"),
    "deviations": ("External_Id__c", "Site__r.Site_Code__c", "Date_Identified__c"),
    "trials_cap_restore": ("Protocol_Number__c", "Enforce_Enrollment_Cap__c"),
}

# Text length limits (metadata length / standard Name length).
MAX_LENGTHS: dict[tuple[str, str], int] = {
    ("trials", "Protocol_Number__c"): 30, ("trials", "Name"): 80, ("trials", "Sponsor_Name__c"): 80,
    ("sites_pass1", "Site_Code__c"): 10, ("sites_pass1", "Name"): 80,
    ("sites_pass1", "City__c"): 60, ("sites_pass1", "Country__c"): 60,
    ("sites_pass2", "Site_Code__c"): 10,
    ("investigators", "Investigator_Code__c"): 10, ("investigators", "Name"): 80,
    ("investigators", "Specialty__c"): 60,
    ("site_investigators", "External_Id__c"): 30, ("site_investigators", "Name"): 80,
    ("participants", "External_Id__c"): 20, ("participants", "Participant_ID__c"): 50,
    ("deviations", "External_Id__c"): 20,
}

# --------------------------------------------------------------------------- #
# Fictional word lists (all invented / generic; no real persons or patients)  #
# --------------------------------------------------------------------------- #

FIRST_NAMES = (
    "Aarav", "Amara", "Anders", "Beatriz", "Callum", "Chidi", "Daria", "Diego", "Elif", "Emeka",
    "Farah", "Felix", "Greta", "Hana", "Ibrahim", "Ingrid", "Jamal", "Jun", "Kavya", "Keiko",
    "Lars", "Leila", "Mateo", "Mei", "Nadia", "Niall", "Olga", "Omar", "Priya", "Quentin",
    "Rania", "Rohan", "Sofia", "Soren", "Tariq", "Thandi", "Uma", "Viktor", "Wen", "Yara",
)
LAST_NAMES = (
    "Abernathy", "Banerjee", "Castellan", "Dvorak", "Eriksen", "Fontaine", "Gundersen", "Haldane",
    "Iyer", "Jankowski", "Kowalczyk", "Lindqvist", "Marchetti", "Nakamura", "Okafor", "Petrov",
    "Quintero", "Raman", "Sandoval", "Tanaka", "Underhill", "Varga", "Whitlock", "Xiong",
    "Yilmaz", "Zielinski", "Adeyemi", "Brandt", "Chaudhry", "Delacroix", "Esposito", "Farouk",
    "Grimaldi", "Hartmann", "Ishikawa", "Joshi", "Kaplan", "Lombardi", "Mbeki", "Novak",
)
SPECIALTIES = (
    "Cardiology", "Endocrinology", "Pulmonology", "Neurology", "Dermatology", "Rheumatology",
    "Gastroenterology", "Nephrology", "Ophthalmology", "Psychiatry", "Internal Medicine",
    "Infectious Disease", "Oncology", "Geriatrics",
)
SPONSORS = (
    "Zephyrion Biosciences", "Quillstone Therapeutics", "Marrowvale Pharma", "Corvane Biologics",
    "Tessaract Medical", "Brannoch Life Sciences",
)
COMPOUND_PREFIXES = ("ZPX", "QRL", "MVT", "CVN", "TSR", "BRN", "KLD", "NXR", "PLM", "VRT")
# (therapeutic-area code, generic condition label) - 11 themes, one per volume trial.
TRIAL_THEMES = (
    ("CARD", "Hypertension"), ("DIAB", "Type 2 Diabetes"), ("RESP", "Asthma"),
    ("NEUR", "Migraine Prevention"), ("DERM", "Atopic Dermatitis"), ("RHEU", "Rheumatoid Arthritis"),
    ("GAST", "Ulcerative Colitis"), ("NEPH", "Chronic Kidney Disease"), ("OPHT", "Dry Eye Disease"),
    ("PSYC", "Major Depressive Disorder"), ("INFD", "Seasonal Influenza Vaccine"),
)
FACILITY_PREFIXES = (
    "Alderbrook", "Brightmoor", "Cedarvale", "Dunmere", "Elmstead", "Fairhollow", "Glenmoor",
    "Hollinwood", "Ironvale", "Juniper Ridge", "Kestrel Point", "Larkfield", "Marlowe Park",
    "Northvale", "Oakhaven", "Pinecrest", "Quillfield", "Rivermead", "Stonebridge", "Thornfield",
    "Umberfield", "Valemont", "Willowmere", "Yarrowdale", "Zephyr Hill", "Ashgrove",
    "Bramblewick", "Copperfield", "Driftwood", "Everbrook",
)
FACILITY_TYPES = (
    "Clinical Research Center", "Research Institute", "Medical Clinic", "Trials Unit",
    "Health Research Hospital",
)
LOCATIONS = (
    ("Pune", "India"), ("Mumbai", "India"), ("Nagpur", "India"), ("Hyderabad", "India"),
    ("Chennai", "India"), ("Bengaluru", "India"), ("Austin", "United States"),
    ("Chicago", "United States"), ("Denver", "United States"), ("Atlanta", "United States"),
    ("Seattle", "United States"), ("Boston", "United States"), ("Toronto", "Canada"),
    ("Vancouver", "Canada"), ("Montreal", "Canada"), ("London", "United Kingdom"),
    ("Manchester", "United Kingdom"), ("Glasgow", "United Kingdom"), ("Berlin", "Germany"),
    ("Munich", "Germany"), ("Hamburg", "Germany"), ("Paris", "France"), ("Lyon", "France"),
    ("Madrid", "Spain"), ("Barcelona", "Spain"), ("M\u00e1laga", "Spain"), ("Rome", "Italy"),
    ("Milan", "Italy"), ("Warsaw", "Poland"), ("Prague", "Czechia"), ("Vienna", "Austria"),
    ("Z\u00fcrich", "Switzerland"), ("Amsterdam", "Netherlands"), ("Stockholm", "Sweden"),
    ("Copenhagen", "Denmark"), ("S\u00e3o Paulo", "Brazil"), ("Buenos Aires", "Argentina"),
    ("Mexico City", "Mexico"), ("Sydney", "Australia"), ("Melbourne", "Australia"),
    ("Auckland", "New Zealand"), ("Tokyo", "Japan"), ("Osaka", "Japan"), ("Seoul", "South Korea"),
    ("Singapore", "Singapore"), ("Johannesburg", "South Africa"), ("Cape Town", "South Africa"),
    ("Nairobi", "Kenya"), ("Cairo", "Egypt"), ("Istanbul", "Turkey"),
)
DEVIATION_TEXT: dict[str, tuple[str, ...]] = {
    "Informed Consent": (
        "Updated consent form version was not re-signed before a study procedure; escalated to the site coordinator.",
        "Consent signature page was missing a witness date; corrected with a documented note to file.",
    ),
    "Eligibility": (
        "Screening laboratory value was reviewed after randomization; eligibility reconfirmed by the investigator.",
        "Inclusion criterion checklist was incomplete at the screening visit; completed retrospectively.",
    ),
    "Safety": (
        "Adverse event was reported {n} days after site awareness; reporting timeline reviewed with staff.",
        "Required safety assessment was performed outside the protocol-specified window.",
    ),
    "Protocol Compliance": (
        "Study visit occurred {n} days outside the allowed window; scheduling process reviewed.",
        "Investigational product dispensing log was completed late; staff retrained.",
        "Visit procedure was performed out of the protocol-specified sequence; documented and reviewed.",
    ),
    "Data Quality": (
        "Case report form entry was completed {n} days after the visit; data entry reminder issued.",
        "Source document and case report form values did not match; query raised and resolved.",
    ),
    "Other": (
        "Site staff delegation log was not updated before a task was performed; log corrected.",
        "Temperature log for study supplies had a documentation gap; storage conditions were verified.",
    ),
}
CROCKFORD = "0123456789ABCDEFGHJKMNPQRSTVWXYZ"

# --------------------------------------------------------------------------- #
# Small helpers                                                               #
# --------------------------------------------------------------------------- #


class ValidationError(Exception):
    """Raised when one or more generator validation checks fail."""

    def __init__(self, errors: list[str]):
        self.errors = errors
        super().__init__(f"{len(errors)} validation check(s) failed")


def rng_for(seed: int, label: str) -> random.Random:
    """Independent, reproducible random stream per entity type."""
    digest = hashlib.sha256(f"trialpulse|{seed}|{label}".encode("utf-8")).digest()
    return random.Random(int.from_bytes(digest[:16], "big"))


def apportion(total: int, weights: list[int]) -> list[int]:
    """Largest-remainder apportionment of ``total`` over integer ``weights``."""
    wsum = sum(weights)
    if wsum <= 0:
        raise ValueError("weights must sum to a positive number")
    quotas = [Fraction(total * w, wsum) for w in weights]
    floors = [int(q) for q in quotas]  # quotas are non-negative
    remainder = total - sum(floors)
    order = sorted(range(len(weights)), key=lambda i: (-(quotas[i] - floors[i]), i))
    for i in order[:remainder]:
        floors[i] += 1
    return floors


def weighted_choice(rng: random.Random, items: tuple[str, ...], weights: tuple[int, ...]) -> str:
    return rng.choices(items, weights=weights, k=1)[0]


def random_code(rng: random.Random, length: int) -> str:
    return "".join(rng.choice(CROCKFORD) for _ in range(length))


def unique_code(rng: random.Random, prefix: str, length: int, used: set[str]) -> str:
    while True:
        code = prefix + random_code(rng, length)
        if code.lower() not in used:
            used.add(code.lower())
            return code


def iso(d: date | None) -> str:
    return "" if d is None else d.isoformat()


def boolean(value: bool) -> str:
    return "true" if value else "false"


def round_half_up_2dp(value: Fraction) -> str:
    dec = Decimal(value.numerator) / Decimal(value.denominator)
    return str(dec.quantize(Decimal("0.01"), rounding=ROUND_HALF_UP))


def _mirror_risk(
    activation: date | None,
    trial_end: date,
    target: int,
    enrolled: int,
    as_of: date,
    threshold_pct: int = RISK_THRESHOLD_PCT,
    min_days: int = RISK_MIN_DAYS_ACTIVE,
) -> tuple[str, Fraction]:
    """VALIDATION-ONLY exact mirror of the blueprint's risk rule (Phase 9 owns the real one).

    Used to prove planted scenarios and to emit reference values.  Writes nothing
    to Salesforce.  Uses exact Fractions so the 70% boundary is not float-fuzzy.
    """
    if activation is None or as_of < activation:
        return "Not Evaluated", Fraction(0)
    days_active = (as_of - activation).days
    if days_active < min_days:
        return "Not Evaluated", Fraction(0)
    window = (trial_end - activation).days
    if window <= 0:
        expected = Fraction(target)
    else:
        expected = Fraction(target) * min(Fraction(1), Fraction(days_active, window))
    threshold = expected * Fraction(threshold_pct, 100)
    return ("At Risk" if Fraction(enrolled) < threshold else "On Track"), expected


# --------------------------------------------------------------------------- #
# Internal records                                                            #
# --------------------------------------------------------------------------- #


@dataclass
class TrialRec:
    index: int
    protocol: str
    name: str
    phase: str
    sponsor: str
    start: date
    end: date
    is_boundary_trial: bool
    is_near_cap: bool
    target: int = 0


@dataclass
class SiteRec:
    code: str
    trial: TrialRec
    name: str
    city: str
    country: str
    role: str = "ordinary"  # ordinary | boundary | zero | deviation
    behind: bool = False
    days_active: int = 0
    activation: date | None = None
    target: int = 0
    status_counts: Counter = field(default_factory=Counter)
    participants: list[dict[str, Any]] = field(default_factory=list)

    @property
    def slot_count(self) -> int:
        return sum(n for s, n in self.status_counts.items() if s in SLOT_STATUSES)


@dataclass
class Dataset:
    tables: dict[str, list[dict[str, str]]]
    planted: dict[str, Any]
    expected_site_rows: list[dict[str, str]]


# --------------------------------------------------------------------------- #
# Generation                                                                  #
# --------------------------------------------------------------------------- #


def build_trials(profile: Profile, seed: int, as_of: date) -> list[TrialRec]:
    rng = rng_for(seed, "trials")
    if profile.trials > len(TRIAL_THEMES):
        raise ValueError("profile asks for more trials than there are themes")
    order = list(range(len(TRIAL_THEMES)))
    rng.shuffle(order)
    trials: list[TrialRec] = []
    for i in range(profile.trials):
        area, condition = TRIAL_THEMES[order[i]]
        is_boundary = i == 0
        is_near_cap = i == profile.trials - 1
        elapsed = rng.randint(330, 540) if is_boundary else rng.randint(260, 540)
        remaining = BOUNDARY_WINDOW_REMAINING_DAYS if is_boundary else rng.randint(90, 360)
        start = as_of - timedelta(days=elapsed)
        end = as_of + timedelta(days=remaining)
        phase = weighted_choice(rng, ("Phase I", "Phase II", "Phase III", "Phase IV"), (10, 35, 45, 10))
        compound = f"{rng.choice(COMPOUND_PREFIXES)}-{rng.randint(100, 999)}"
        trials.append(TrialRec(
            index=i,
            protocol=f"TP-{start.year}-{area}-{i + 1:02d}",
            name=f"Study {compound} in {condition} ({phase})",
            phase=phase,
            sponsor=rng.choice(SPONSORS),
            start=start,
            end=end,
            is_boundary_trial=is_boundary,
            is_near_cap=is_near_cap,
        ))
    return trials


def build_sites(profile: Profile, trials: list[TrialRec], seed: int) -> list[SiteRec]:
    rng = rng_for(seed, "sites")
    per_trial = apportion(profile.sites, [rng.randint(85, 115) for _ in trials])
    sites: list[SiteRec] = []
    used_names: set[str] = set()
    seq = 0
    for trial, count in zip(trials, per_trial):
        for _ in range(count):
            seq += 1
            city, country = rng.choice(LOCATIONS)
            base = f"{rng.choice(FACILITY_PREFIXES)} {rng.choice(FACILITY_TYPES)} - {city}"
            name, suffix = base, 1
            while name.lower() in used_names:
                suffix += 1
                name = f"{base} {suffix}"
            used_names.add(name.lower())
            sites.append(SiteRec(code=f"T{trial.index + 1:02d}-{seq:04d}", trial=trial,
                                 name=name, city=city, country=country))
    return sites


def assign_roles(profile: Profile, sites: list[SiteRec], seed: int) -> None:
    """Pick planted-scenario sites and the behind-pace set (deterministic)."""
    rng = rng_for(seed, "roles")
    boundary_pool = [s for s in sites if s.trial.is_boundary_trial]
    boundary = rng.choice(boundary_pool)
    boundary.role = "boundary"
    zero = rng.choice([s for s in sites if s.role == "ordinary"])
    zero.role = "zero"
    deviation = rng.choice([s for s in sites if s.role == "ordinary"])
    deviation.role = "deviation"
    behind_total = int((BEHIND_PACE_FRACTION * profile.sites) + Fraction(1, 2))  # round half up
    behind_ordinary = max(0, behind_total - 1)  # the zero-enrollment site is itself At Risk
    candidates = [s for s in sites if s.role == "ordinary"]
    if behind_ordinary > len(candidates):
        raise ValueError("not enough ordinary sites for the behind-pace set")
    for s in rng.sample(candidates, behind_ordinary):
        s.behind = True


def assign_activation_dates(sites: list[SiteRec], as_of: date, seed: int) -> None:
    rng = rng_for(seed, "activation")
    for s in sites:
        elapsed = (as_of - s.trial.start).days
        remaining = (s.trial.end - as_of).days
        if s.role == "boundary":
            days = remaining  # ratio days_active / window == 1/2 exactly
        elif s.role == "zero":
            days = 45
        else:
            low = max(120, -(-remaining // 2))  # ceil(remaining / 2)
            days = rng.randint(low, elapsed - 7)
        s.days_active = days
        s.activation = as_of - timedelta(days=days)


def allocate_participants(profile: Profile, sites: list[SiteRec], seed: int) -> dict[str, int]:
    """Exact global status counts, dealt to sites; planted sites get fixed mixes."""
    rng = rng_for(seed, "allocation")
    statuses = [s for s, _ in STATUS_MIX]
    global_counts = dict(zip(statuses, apportion(profile.participants, [p for _, p in STATUS_MIX])))

    boundary = next(s for s in sites if s.role == "boundary")
    zero = next(s for s in sites if s.role == "zero")
    boundary.status_counts = Counter(dict(zip(
        statuses, apportion(profile.boundary_site_participants, [p for _, p in STATUS_MIX]))))
    if boundary.slot_count % 7 != 0:
        raise ValueError("boundary site enrolled count must be a multiple of 7")
    zero.status_counts = Counter(dict(profile.zero_site_status_counts))

    pool_counts = dict(global_counts)
    for s in (boundary, zero):
        for status, n in s.status_counts.items():
            pool_counts[status] -= n
    if any(n < 0 for n in pool_counts.values()):
        raise ValueError("planted sites consume more participants than the global mix allows")

    others = [s for s in sites if s.role not in ("boundary", "zero")]
    pool_total = sum(pool_counts.values())
    sizes = apportion(pool_total, [rng.randint(75, 125) for _ in others])
    pool = [status for status in statuses for _ in range(pool_counts[status])]
    rng.shuffle(pool)
    cursor = 0
    for s, size in zip(others, sizes):
        s.status_counts = Counter(pool[cursor:cursor + size])
        cursor += size
    return global_counts


def assign_site_targets(sites: list[SiteRec], as_of: date, seed: int) -> None:
    """Steer pace through Enrollment_Target__c (site-level) with exact arithmetic."""
    rng = rng_for(seed, "targets")
    for s in sites:
        enrolled = s.slot_count
        window = (s.trial.end - s.activation).days
        ratio = Fraction(s.days_active, window)
        if s.role == "boundary":
            # expected = target * 1/2 must equal enrolled / 0.7 exactly.
            s.target = (20 * enrolled) // 7
        elif s.role == "zero":
            s.target = rng.randint(60, 120)
        elif s.behind:
            margin = Fraction(rng.randint(125, 190), 100)
            raw = Fraction(enrolled) / (Fraction(RISK_THRESHOLD_PCT, 100) * ratio) * margin
            s.target = -(-raw.numerator // raw.denominator)  # ceil
        else:
            margin = Fraction(rng.randint(60, 92), 100)
            raw = Fraction(enrolled) / (Fraction(RISK_THRESHOLD_PCT, 100) * ratio) * margin
            s.target = max(1, raw.numerator // raw.denominator)  # floor
        # Exact verification / nudge so the intended class is guaranteed.
        want = {"boundary": "On Track", "zero": "At Risk"}.get(s.role, "At Risk" if s.behind else "On Track")
        for _ in range(1000):
            status, _exp = _mirror_risk(s.activation, s.trial.end, s.target, enrolled, as_of)
            if status == want:
                break
            if s.role == "boundary":
                raise ValueError("boundary site is not On Track at the exact threshold")
            s.target += 1 if want == "At Risk" else -1
            s.target = max(1, s.target)
        if not 1 <= s.target <= 99999:
            raise ValueError(f"site target out of range for {s.code}: {s.target}")


def build_participants(sites: list[SiteRec], as_of: date, seed: int) -> None:
    """Create participant dicts with valid, rule-compliant dates (sorted by site)."""
    rng = rng_for(seed, "participants")
    ext_rng = rng_for(seed, "participant-external-ids")
    ext_used: set[str] = set()
    age_items = ("18-29", "30-44", "45-59", "60-74", "75+")
    age_weights = (14, 28, 28, 22, 8)
    reasons = PICKLISTS["Participant__c.Screen_Fail_Reason__c"]
    reason_weights = (30, 22, 20, 10, 8, 10)
    for s in sites:
        assert s.activation is not None
        recs: list[dict[str, Any]] = []
        for status, count in sorted(s.status_counts.items()):
            for _ in range(count):
                consent_off = weighted_choice(rng, ("0", "1", "2"), (80, 12, 8))
                consent_off_days = int(consent_off)
                enroll_lag = rng.randint(1, 21)
                screening: date
                consent: date | None
                enrollment: date | None = None
                reason = ""
                if status in SLOT_STATUSES:
                    extra = {"Enrolled": 0, "Withdrawn": 14, "Completed": 60}[status]
                    latest = as_of - timedelta(days=consent_off_days + enroll_lag + extra)
                    span = (latest - s.activation).days
                    screening = s.activation + timedelta(days=rng.randint(0, span))
                    consent = screening + timedelta(days=consent_off_days)
                    enrollment = consent + timedelta(days=enroll_lag)
                elif status == "Screening":
                    earliest = max(s.activation, as_of - timedelta(days=28))
                    screening = earliest + timedelta(days=rng.randint(0, (as_of - earliest).days))
                    consent = min(screening + timedelta(days=consent_off_days), as_of)
                    if rng.randint(1, 100) <= 10:
                        consent = None  # consent still pending
                else:  # Screen Failed
                    latest = as_of - timedelta(days=3)
                    screening = s.activation + timedelta(days=rng.randint(0, (latest - s.activation).days))
                    consent = screening + timedelta(days=consent_off_days)
                    reason = weighted_choice(rng, reasons, reason_weights)
                recs.append({
                    "External_Id__c": unique_code(ext_rng, "P", 13, ext_used),
                    "Status__c": status,
                    "Screening_Date__c": screening,
                    "Consent_Date__c": consent,
                    "Enrollment_Date__c": enrollment,
                    "Screen_Fail_Reason__c": reason,
                    "Age_Band__c": weighted_choice(rng, age_items, age_weights),
                })
        recs.sort(key=lambda r: (r["Screening_Date__c"], r["External_Id__c"]))
        s.participants = recs


def assign_trial_targets(trials: list[TrialRec], sites: list[SiteRec], seed: int) -> None:
    """Trial cap target stays above loaded slot count; one trial sits at ~98%."""
    rng = rng_for(seed, "trial-targets")
    for t in trials:
        slots = sum(s.slot_count for s in sites if s.trial is t)
        if t.is_near_cap:
            target = int((Fraction(slots) / NEAR_CAP_RATIO) + Fraction(1, 2))  # round half up
            if target <= slots:
                target = slots + 1
        else:
            target = -(-slots * rng.randint(112, 160) // 100)  # ceil(slots * 1.12 .. 1.60)
        t.target = target


@dataclass
class InvestigatorRec:
    code: str
    name: str
    specialty: str
    email: str
    active: bool


def build_investigators(profile: Profile, seed: int) -> list[InvestigatorRec]:
    rng = rng_for(seed, "investigators")
    n_inactive = int((Fraction(profile.investigators, 20)) + Fraction(1, 2))  # ~5%
    inactive_idx = set(rng.sample(range(profile.investigators), n_inactive))
    used_names: set[str] = set()
    out: list[InvestigatorRec] = []
    for i in range(profile.investigators):
        while True:
            first, last = rng.choice(FIRST_NAMES), rng.choice(LAST_NAMES)
            if (first, last) not in used_names:
                used_names.add((first, last))  # type: ignore[arg-type]
                break
        code = f"INV{i + 1:04d}"
        out.append(InvestigatorRec(
            code=code,
            name=f"Dr. {first} {last}",
            specialty=rng.choice(SPECIALTIES),
            email=f"{first.lower()}.{last.lower()}.{i + 1:03d}@example.org",
            active=i not in inactive_idx,
        ))
    return out


def build_site_investigator_links(
    profile: Profile, sites: list[SiteRec], investigators: list[InvestigatorRec], seed: int
) -> list[dict[str, str]]:
    rng = rng_for(seed, "site-investigators")
    active = [inv for inv in investigators if inv.active]
    rng.shuffle(active)
    linked: dict[str, set[str]] = defaultdict(set)  # site code -> investigator codes
    used_inv: set[str] = set()
    links: list[tuple[SiteRec, InvestigatorRec, str]] = []
    for i, s in enumerate(sites):  # exactly one Principal per site (VR: PI_Count >= 1)
        inv = active[i % len(active)]
        links.append((s, inv, "Principal"))
        linked[s.code].add(inv.code)
        used_inv.add(inv.code)
    sub_total = profile.site_investigator_links - len(sites)
    if sub_total < 0:
        raise ValueError("profile has fewer links than sites; every site needs a Principal")
    sub_sites: list[SiteRec] = []
    pool = list(sites)
    while len(sub_sites) < sub_total:
        rng.shuffle(pool)
        sub_sites.extend(pool[: sub_total - len(sub_sites)])
    for s in sub_sites:
        unused = [inv for inv in investigators if inv.code not in used_inv and inv.code not in linked[s.code]]
        choices = unused or [inv for inv in investigators if inv.code not in linked[s.code]]
        inv = rng.choice(choices)
        links.append((s, inv, "Sub-Investigator"))
        linked[s.code].add(inv.code)
        used_inv.add(inv.code)
    links.sort(key=lambda t: (t[0].code, 0 if t[2] == "Principal" else 1, t[1].code))
    return [{
        "External_Id__c": f"{s.code}_{inv.code}",
        "Name": f"{s.code} - {inv.name}",
        "Site__r.Site_Code__c": s.code,
        "Investigator__r.Investigator_Code__c": inv.code,
        "Role__c": role,
    } for s, inv, role in links]


def build_deviations(
    profile: Profile, sites: list[SiteRec], as_of: date, seed: int
) -> list[dict[str, str]]:
    rng = rng_for(seed, "deviations")
    ext_rng = rng_for(seed, "deviation-external-ids")
    ext_used: set[str] = set()
    planted_site = next(s for s in sites if s.role == "deviation")
    others = [s for s in sites if s is not planted_site]
    planted_n = profile.planted_deviation_count
    ordinary_n = profile.deviations - planted_n
    per_site_cap = (planted_n - 1) // 2  # keeps planted site >= 2x any other site
    if per_site_cap * len(others) < ordinary_n:
        raise ValueError("cannot spread ordinary deviations under the per-site cap")
    counts: Counter = Counter()
    assignments: list[SiteRec] = [planted_site] * planted_n
    while len(assignments) < profile.deviations:
        s = rng.choice(others)
        if counts[s.code] >= per_site_cap:
            continue
        counts[s.code] += 1
        assignments.append(s)

    cats = PICKLISTS["Protocol_Deviation__c.Category__c"]
    cat_weights = (12, 14, 10, 36, 22, 6)
    rows: list[dict[str, str]] = []
    for s in assignments:
        is_planted = s is planted_site
        category = weighted_choice(rng, cats, cat_weights)
        severity = weighted_choice(rng, ("Minor", "Major", "Critical"), (25, 45, 30) if is_planted else (60, 30, 10))
        link_participant = category in ("Informed Consent", "Eligibility") or rng.randint(1, 100) <= (80 if is_planted else 70)
        participant = rng.choice(s.participants) if (link_participant and s.participants) else None
        earliest = participant["Screening_Date__c"] if participant else s.activation
        assert earliest is not None
        identified = earliest + timedelta(days=rng.randint(0, (as_of - earliest).days))
        age = (as_of - identified).days
        if is_planted:
            w_closed = (35, 15, 10)[0 if age > 90 else (1 if age > 30 else 2)]
            status_w = (max(5, 100 - 2 * w_closed - 20), 20, w_closed)  # Open, Under Review, Closed
        else:
            w_closed = (75, 45, 10)[0 if age > 90 else (1 if age > 30 else 2)]
            status_w = (max(5, 100 - w_closed - 25), 25, w_closed)
        status = weighted_choice(rng, ("Open", "Under Review", "Closed"), status_w)
        if severity == "Minor":
            approval = "Not Required"
        elif status == "Closed":
            approval = "Approved"  # Major_Critical_Deviation_Requires_Approv
        elif status == "Under Review":
            approval = weighted_choice(rng, ("Pending", "Rejected"), (85, 15))
        else:
            approval = "Pending"
        template = rng.choice(DEVIATION_TEXT[category])
        rows.append({
            "External_Id__c": unique_code(ext_rng, "DEV-", 12, ext_used),
            "Site__r.Site_Code__c": s.code,
            "Participant__r.External_Id__c": participant["External_Id__c"] if participant else "",
            "Severity__c": severity,
            "Status__c": status,
            "Category__c": category,
            "Approval_Status__c": approval,
            "Date_Identified__c": iso(identified),
            "Description__c": template.format(n=rng.randint(2, 14)),
        })
    rows.sort(key=lambda r: (r["Site__r.Site_Code__c"], r["Date_Identified__c"], r["External_Id__c"]))
    return rows


def generate(profile: Profile, seed: int, as_of: date) -> Dataset:
    trials = build_trials(profile, seed, as_of)
    sites = build_sites(profile, trials, seed)
    assign_roles(profile, sites, seed)
    assign_activation_dates(sites, as_of, seed)
    global_counts = allocate_participants(profile, sites, seed)
    assign_site_targets(sites, as_of, seed)
    build_participants(sites, as_of, seed)
    assign_trial_targets(trials, sites, seed)
    investigators = build_investigators(profile, seed)
    link_rows = build_site_investigator_links(profile, sites, investigators, seed)
    deviation_rows = build_deviations(profile, sites, as_of, seed)

    tables: dict[str, list[dict[str, str]]] = {key: [] for key, *_ in FILE_SPECS}
    for t in sorted(trials, key=lambda x: x.protocol):
        tables["trials"].append({
            "Protocol_Number__c": t.protocol, "Name": t.name, "Status__c": "Recruiting",
            "Phase__c": t.phase, "Sponsor_Name__c": t.sponsor,
            "Target_Enrollment__c": str(t.target),
            "Enrollment_Start_Date__c": iso(t.start), "Enrollment_End_Date__c": iso(t.end),
            "Enrollment_Window_days__c": str((t.end - t.start).days),
            "Enforce_Enrollment_Cap__c": boolean(False),
        })
        tables["trials_cap_restore"].append({
            "Protocol_Number__c": t.protocol, "Enforce_Enrollment_Cap__c": boolean(True),
        })
    for s in sites:  # already in creation (trial, sequence) order == code order
        tables["sites_pass1"].append({
            "Site_Code__c": s.code, "Name": s.name,
            "Trial__r.Protocol_Number__c": s.trial.protocol, "Status__c": "Selected",
            "City__c": s.city, "Country__c": s.country, "Enrollment_Target__c": str(s.target),
        })
        tables["sites_pass2"].append({
            "Site_Code__c": s.code, "Status__c": "Activated", "Activation_Date__c": iso(s.activation),
        })
    for inv in investigators:
        tables["investigators"].append({
            "Investigator_Code__c": inv.code, "Name": inv.name, "Specialty__c": inv.specialty,
            "Email__c": inv.email, "Active__c": boolean(inv.active),
        })
    tables["site_investigators"] = link_rows
    seq = 0
    for s in sites:  # sorted by site, then screening date, then external id
        for p in s.participants:
            seq += 1
            tables["participants"].append({
                "External_Id__c": p["External_Id__c"],
                "Participant_ID__c": f"PID-{seq:06d}",
                "Site__r.Site_Code__c": s.code,
                "Status__c": p["Status__c"],
                "Screening_Date__c": iso(p["Screening_Date__c"]),
                "Consent_Date__c": iso(p["Consent_Date__c"]),
                "Consent_Obtained__c": boolean(p["Consent_Date__c"] is not None),
                "Enrollment_Date__c": iso(p["Enrollment_Date__c"]),
                "Screen_Fail_Reason__c": p["Screen_Fail_Reason__c"],
                "Age_Band__c": p["Age_Band__c"],
            })
    tables["deviations"] = deviation_rows

    expected_rows: list[dict[str, str]] = []
    behind_sites: list[str] = []
    for s in sites:
        status, expected = _mirror_risk(s.activation, s.trial.end, s.target, s.slot_count, as_of)
        if status == "At Risk":
            behind_sites.append(s.code)
        expected_rows.append({
            "Site_Code__c": s.code, "Trial_Protocol_Number": s.trial.protocol,
            "Enrollment_Target__c": str(s.target),
            "Expected_Screened_Count": str(sum(s.status_counts.values())),
            "Expected_Enrolled_Count": str(s.slot_count),
            "Expected_Enrolled_Value": round_half_up_2dp(expected),
            "Expected_Risk_Status": status,
        })
    planted = {
        "boundary_site": next(s.code for s in sites if s.role == "boundary"),
        "zero_enrollment_site": next(s.code for s in sites if s.role == "zero"),
        "deviation_site": next(s.code for s in sites if s.role == "deviation"),
        "near_cap_trial": next(t.protocol for t in trials if t.is_near_cap),
        "at_risk_sites": sorted(behind_sites),
        "global_status_counts": global_counts,
    }
    return Dataset(tables=tables, planted=planted, expected_site_rows=expected_rows)


# --------------------------------------------------------------------------- #
# Validation (operates on the exact rows that will be written)                #
# --------------------------------------------------------------------------- #


def _d(value: str) -> date:
    return date.fromisoformat(value)


def validate_record_counts(ds: Dataset, profile: Profile, errors: list[str]) -> None:
    expected = {
        "trials": profile.trials, "trials_cap_restore": profile.trials,
        "sites_pass1": profile.sites, "sites_pass2": profile.sites,
        "investigators": profile.investigators,
        "site_investigators": profile.site_investigator_links,
        "participants": profile.participants, "deviations": profile.deviations,
    }
    for key, want in expected.items():
        got = len(ds.tables[key])
        if got != want:
            errors.append(f"[counts] {key}: expected {want}, got {got}")


def validate_headers_and_values(ds: Dataset, errors: list[str]) -> None:
    for key, filename, headers, sf_object in FILE_SPECS:
        forbidden = FORBIDDEN_COLUMNS[sf_object]
        bad = [h for h in headers if h in forbidden]
        if bad:
            errors.append(f"[headers] {filename}: forbidden system-managed columns {bad}")
        for i, row in enumerate(ds.tables[key], start=2):
            if list(row.keys()) != headers:
                errors.append(f"[headers] {filename} row {i}: columns differ from header")
                break
        for col in REQUIRED_COLUMNS.get(key, ()):
            blanks = sum(1 for r in ds.tables[key] if r.get(col, "") == "")
            if blanks:
                errors.append(f"[required] {filename}: {blanks} blank value(s) in required column {col}")
        for (k, col), limit in MAX_LENGTHS.items():
            if k != key:
                continue
            too_long = sum(1 for r in ds.tables[key] if len(r.get(col, "")) > limit)
            if too_long:
                errors.append(f"[length] {filename}: {too_long} value(s) in {col} exceed {limit} characters")
        for pick_key, allowed in PICKLISTS.items():
            obj, col = pick_key.split(".")
            if obj != sf_object:
                continue
            for r in ds.tables[key]:
                v = r.get(col)
                if v not in (None, "") and v not in allowed:
                    errors.append(f"[picklist] {filename}: invalid {col} value {v!r}")
                    break
        for r in ds.tables[key]:
            for col, v in r.items():
                if col.endswith("__c") and v not in ("true", "false") and col in (
                        "Enforce_Enrollment_Cap__c", "Active__c", "Consent_Obtained__c") :
                    errors.append(f"[boolean] {filename}: {col} must be true/false, got {v!r}")
                    break


def validate_unique_external_ids(ds: Dataset, errors: list[str]) -> None:
    checks = [
        ("trials", "Protocol_Number__c"), ("sites_pass1", "Site_Code__c"),
        ("sites_pass2", "Site_Code__c"), ("investigators", "Investigator_Code__c"),
        ("site_investigators", "External_Id__c"), ("participants", "External_Id__c"),
        ("participants", "Participant_ID__c"), ("deviations", "External_Id__c"),
    ]
    for key, col in checks:
        seen: Counter = Counter(r[col].lower() for r in ds.tables[key])
        dupes = [v for v, n in seen.items() if n > 1]
        if dupes:
            errors.append(f"[duplicates] {key}.{col}: {len(dupes)} duplicate value(s), e.g. {dupes[:3]}")
    pairs = Counter((r["Site__r.Site_Code__c"], r["Investigator__r.Investigator_Code__c"])
                    for r in ds.tables["site_investigators"])
    if any(n > 1 for n in pairs.values()):
        errors.append("[duplicates] site_investigators: repeated (site, investigator) pair")
    for r in ds.tables["site_investigators"]:
        want = f"{r['Site__r.Site_Code__c']}_{r['Investigator__r.Investigator_Code__c']}"
        if r["External_Id__c"] != want:
            errors.append("[external-id] site_investigators External_Id__c is not SiteCode_InvestigatorCode")
            break
    if [r["Site_Code__c"] for r in ds.tables["sites_pass1"]] != [r["Site_Code__c"] for r in ds.tables["sites_pass2"]]:
        errors.append("[duplicates] sites_pass1 and sites_pass2 do not cover the same Site_Code__c values in the same order")


def validate_relationships(ds: Dataset, errors: list[str]) -> None:
    protocols = {r["Protocol_Number__c"] for r in ds.tables["trials"]}
    if {r["Protocol_Number__c"] for r in ds.tables["trials_cap_restore"]} != protocols:
        errors.append("[relationships] cap-restore file does not match the trial file")
    sites = {r["Site_Code__c"] for r in ds.tables["sites_pass1"]}
    invs = {r["Investigator_Code__c"] for r in ds.tables["investigators"]}
    for r in ds.tables["sites_pass1"]:
        if r["Trial__r.Protocol_Number__c"] not in protocols:
            errors.append(f"[relationships] site {r['Site_Code__c']} references unknown trial")
    for r in ds.tables["site_investigators"]:
        if r["Site__r.Site_Code__c"] not in sites:
            errors.append(f"[relationships] link {r['External_Id__c']} references unknown site")
        if r["Investigator__r.Investigator_Code__c"] not in invs:
            errors.append(f"[relationships] link {r['External_Id__c']} references unknown investigator")
    principals = Counter(r["Site__r.Site_Code__c"] for r in ds.tables["site_investigators"] if r["Role__c"] == "Principal")
    for code in sites:  # Activated_Site_Requires_Activation_Date needs PI_Count >= 1
        if principals[code] < 1:
            errors.append(f"[relationships] site {code} will be Activated but has no Principal link")
    linked_inv = {r["Investigator__r.Investigator_Code__c"] for r in ds.tables["site_investigators"]}
    if invs - linked_inv:
        errors.append(f"[relationships] {len(invs - linked_inv)} investigator(s) have no site link")
    part_site = {}
    for r in ds.tables["participants"]:
        if r["Site__r.Site_Code__c"] not in sites:
            errors.append(f"[relationships] participant {r['External_Id__c']} references unknown site")
        part_site[r["External_Id__c"]] = r["Site__r.Site_Code__c"]
    for r in ds.tables["deviations"]:
        if r["Site__r.Site_Code__c"] not in sites:
            errors.append(f"[relationships] deviation {r['External_Id__c']} references unknown site")
        pid = r["Participant__r.External_Id__c"]
        if pid and part_site.get(pid) != r["Site__r.Site_Code__c"]:
            errors.append(f"[relationships] deviation {r['External_Id__c']} links a participant from a different site")


def validate_dates_and_rules(ds: Dataset, as_of: date, errors: list[str]) -> None:
    trial_by_protocol = {}
    for r in ds.tables["trials"]:
        start, end = _d(r["Enrollment_Start_Date__c"]), _d(r["Enrollment_End_Date__c"])
        trial_by_protocol[r["Protocol_Number__c"]] = (start, end)
        if not end > start:
            errors.append(f"[dates] {r['Protocol_Number__c']}: end date not after start date")
        if int(r["Target_Enrollment__c"]) < 1:
            errors.append(f"[dates] {r['Protocol_Number__c']}: target below 1")
        if int(r["Enrollment_Window_days__c"]) != (end - start).days:
            errors.append(f"[dates] {r['Protocol_Number__c']}: Enrollment_Window_days__c does not match dates")
        if not start <= as_of < end:
            errors.append(f"[dates] {r['Protocol_Number__c']}: as-of date is outside the enrollment window")
    site_trial = {r["Site_Code__c"]: r["Trial__r.Protocol_Number__c"] for r in ds.tables["sites_pass1"]}
    for r in ds.tables["sites_pass1"]:
        if int(r["Enrollment_Target__c"]) < 1:
            errors.append(f"[dates] site {r['Site_Code__c']}: Enrollment_Target__c below 1 (Enrollment_Target_Must_Be_Positive)")
        if r["Status__c"] != "Selected":
            errors.append(f"[two-pass] site {r['Site_Code__c']}: pass 1 must load as Selected")
    activation = {}
    for r in ds.tables["sites_pass2"]:
        act = _d(r["Activation_Date__c"])
        activation[r["Site_Code__c"]] = act
        start, end = trial_by_protocol[site_trial[r["Site_Code__c"]]]
        if r["Status__c"] != "Activated":
            errors.append(f"[two-pass] site {r['Site_Code__c']}: pass 2 must set Activated")
        if not start <= act <= as_of - timedelta(days=RISK_MIN_DAYS_ACTIVE):
            errors.append(f"[dates] site {r['Site_Code__c']}: activation date {act} outside trial window / too recent")
    part_screen: dict[str, date] = {}
    for r in ds.tables["participants"]:
        pid, site = r["External_Id__c"], r["Site__r.Site_Code__c"]
        status = r["Status__c"]
        screening = _d(r["Screening_Date__c"])
        consent = _d(r["Consent_Date__c"]) if r["Consent_Date__c"] else None
        enroll = _d(r["Enrollment_Date__c"]) if r["Enrollment_Date__c"] else None
        part_screen[pid] = screening
        if screening < activation[site] or screening > as_of:
            errors.append(f"[dates] participant {pid}: screening date outside [activation, as-of]")
        if consent is not None and (consent > as_of or consent < activation[site]):
            errors.append(f"[dates] participant {pid}: consent date outside [activation, as-of]")
        if r["Consent_Obtained__c"] != boolean(consent is not None):
            errors.append(f"[dates] participant {pid}: Consent_Obtained__c disagrees with Consent_Date__c")
        if status in SLOT_STATUSES:
            if consent is None:
                errors.append(f"[rules] participant {pid}: {status} requires a consent date (Enrollment_Requires_Valid_Consent)")
            if enroll is None:
                errors.append(f"[rules] participant {pid}: {status} must carry an enrollment date")
        else:
            if enroll is not None:
                errors.append(f"[rules] participant {pid}: {status} must not carry an enrollment date")
        if enroll is not None:
            if enroll < screening:
                errors.append(f"[rules] participant {pid}: enrollment before screening (Enrollment_Date_After_Screening_Date)")
            if consent is not None and consent > enroll:
                errors.append(f"[dates] participant {pid}: consent after enrollment")
            if enroll > as_of:
                errors.append(f"[dates] participant {pid}: enrollment date in the future")
        if status == "Screen Failed" and not r["Screen_Fail_Reason__c"]:
            errors.append(f"[rules] participant {pid}: Screen Failed without reason (Require_Screen_Fail_Reason)")
        if status != "Screen Failed" and r["Screen_Fail_Reason__c"]:
            errors.append(f"[rules] participant {pid}: screen-fail reason on a {status} participant")
    for r in ds.tables["deviations"]:
        site = r["Site__r.Site_Code__c"]
        identified = _d(r["Date_Identified__c"])
        if identified < activation[site] or identified > as_of:
            errors.append(f"[dates] deviation {r['External_Id__c']}: date identified outside [activation, as-of]")
        pid = r["Participant__r.External_Id__c"]
        if pid and identified < part_screen[pid]:
            errors.append(f"[dates] deviation {r['External_Id__c']}: identified before participant screening")
        if r["Severity__c"] in ("Major", "Critical") and r["Status__c"] == "Closed" and r["Approval_Status__c"] != "Approved":
            errors.append(f"[rules] deviation {r['External_Id__c']}: Major/Critical closed without approval (Major_Critical_Deviation_Requires_Approv)")


def validate_status_distribution(ds: Dataset, profile: Profile, errors: list[str]) -> None:
    got = Counter(r["Status__c"] for r in ds.tables["participants"])
    want = dict(zip([s for s, _ in STATUS_MIX], apportion(profile.participants, [p for _, p in STATUS_MIX])))
    for status, n in want.items():
        if got.get(status, 0) != n:
            errors.append(f"[distribution] {status}: expected {n}, got {got.get(status, 0)}")


def validate_sorting(ds: Dataset, errors: list[str]) -> None:
    codes = [r["Site__r.Site_Code__c"] for r in ds.tables["participants"]]
    if codes != sorted(codes):
        errors.append("[sorting] participants are not sorted by site code")
    seen: set[str] = set()
    previous = None
    for c in codes:  # each site's rows must be one contiguous block
        if c != previous:
            if c in seen:
                errors.append(f"[sorting] participants of site {c} are not contiguous")
                break
            seen.add(c)
            previous = c


def validate_planted_scenarios(ds: Dataset, profile: Profile, as_of: date, errors: list[str]) -> None:
    trial_info = {r["Protocol_Number__c"]: (_d(r["Enrollment_End_Date__c"]), int(r["Target_Enrollment__c"]))
                  for r in ds.tables["trials"]}
    site_trial = {r["Site_Code__c"]: r["Trial__r.Protocol_Number__c"] for r in ds.tables["sites_pass1"]}
    site_target = {r["Site_Code__c"]: int(r["Enrollment_Target__c"]) for r in ds.tables["sites_pass1"]}
    activation = {r["Site_Code__c"]: _d(r["Activation_Date__c"]) for r in ds.tables["sites_pass2"]}
    enrolled: Counter = Counter()
    trial_slots: Counter = Counter()
    for r in ds.tables["participants"]:
        if r["Status__c"] in SLOT_STATUSES:
            enrolled[r["Site__r.Site_Code__c"]] += 1
            trial_slots[site_trial[r["Site__r.Site_Code__c"]]] += 1

    at_risk: list[str] = []
    exactly_on_boundary: list[str] = []
    zero_enrolled: list[str] = []
    for code in site_trial:
        end, _ = trial_info[site_trial[code]]
        status, expected = _mirror_risk(activation[code], end, site_target[code], enrolled[code], as_of)
        if status == "At Risk":
            at_risk.append(code)
        if status != "Not Evaluated" and Fraction(enrolled[code]) == expected * Fraction(RISK_THRESHOLD_PCT, 100):
            exactly_on_boundary.append(code)
            if status != "On Track":
                errors.append(f"[planted] boundary site {code} must evaluate On Track at exactly {RISK_THRESHOLD_PCT}%")
        if enrolled[code] == 0:
            zero_enrolled.append(code)

    want_at_risk = int((BEHIND_PACE_FRACTION * profile.sites) + Fraction(1, 2))
    if len(at_risk) != want_at_risk:
        errors.append(f"[planted] behind-pace sites: expected {want_at_risk} (~10% of {profile.sites}), got {len(at_risk)}")
    if sorted(at_risk) != ds.planted["at_risk_sites"]:
        errors.append("[planted] At Risk site set differs from the manifest set")
    if exactly_on_boundary != [ds.planted["boundary_site"]]:
        errors.append(f"[planted] expected exactly one site on the {RISK_THRESHOLD_PCT}% boundary "
                      f"({ds.planted['boundary_site']}), found {exactly_on_boundary}")
    if zero_enrolled != [ds.planted["zero_enrollment_site"]]:
        errors.append(f"[planted] expected exactly one zero-enrollment Activated site "
                      f"({ds.planted['zero_enrollment_site']}), found {zero_enrolled}")
    zero = ds.planted["zero_enrollment_site"]
    if (as_of - activation[zero]).days < RISK_MIN_DAYS_ACTIVE:
        errors.append("[planted] zero-enrollment site is too new to be risk-evaluated")

    ratios: dict[str, Fraction] = {}
    for protocol, (_end, target) in trial_info.items():
        slots = trial_slots[protocol]
        ratios[protocol] = Fraction(slots, target)
        if slots >= target:
            errors.append(f"[planted] trial {protocol}: loaded slot count {slots} reaches target {target}; cap would be violated")
    near = [p for p, ratio in ratios.items() if ratio >= Fraction(95, 100)]
    if near != [ds.planted["near_cap_trial"]]:
        errors.append(f"[planted] expected exactly one trial near its cap ({ds.planted['near_cap_trial']}), found {near}")
    elif not Fraction(97, 100) <= ratios[near[0]] <= Fraction(99, 100):
        errors.append(f"[planted] near-cap trial ratio {float(ratios[near[0]]):.4f} is not ~98%")

    dev_counts = Counter(r["Site__r.Site_Code__c"] for r in ds.tables["deviations"])
    planted_site = ds.planted["deviation_site"]
    others = [n for code, n in dev_counts.items() if code != planted_site]
    mean = Fraction(profile.deviations, profile.sites)
    if dev_counts[planted_site] != profile.planted_deviation_count:
        errors.append(f"[planted] deviation site has {dev_counts[planted_site]} deviations, expected {profile.planted_deviation_count}")
    if others and dev_counts[planted_site] < 2 * max(others):
        errors.append("[planted] deviation site is not at least 2x the next busiest site")
    if dev_counts[planted_site] < 3 * mean:
        errors.append("[planted] deviation site is not at least 3x the mean deviations per site")
    if planted_site in at_risk:
        errors.append("[planted] deviation site should be an ordinary On Track site")


def validate_dataset(ds: Dataset, profile: Profile, as_of: date) -> None:
    """Run every check; raise ValidationError listing ALL failures.

    Each stage is guarded: if earlier problems leave the data too inconsistent for
    a later stage to run (for example an unknown site code), that stage reports a
    clear message instead of crashing with a raw traceback.
    """
    errors: list[str] = []
    stages = (
        ("record counts", lambda: validate_record_counts(ds, profile, errors)),
        ("headers and values", lambda: validate_headers_and_values(ds, errors)),
        ("unique external IDs", lambda: validate_unique_external_ids(ds, errors)),
        ("relationships", lambda: validate_relationships(ds, errors)),
        ("dates and rules", lambda: validate_dates_and_rules(ds, as_of, errors)),
        ("status distribution", lambda: validate_status_distribution(ds, profile, errors)),
        ("sorting", lambda: validate_sorting(ds, errors)),
        ("planted scenarios", lambda: validate_planted_scenarios(ds, profile, as_of, errors)),
    )
    for label, stage in stages:
        try:
            stage()
        except (KeyError, ValueError, TypeError, IndexError, ZeroDivisionError) as exc:
            errors.append(f"[{label}] check could not complete because the data is inconsistent "
                          f"({type(exc).__name__}: {exc}); fix the earlier errors first")
    if errors:
        raise ValidationError(errors)


# --------------------------------------------------------------------------- #
# Output                                                                      #
# --------------------------------------------------------------------------- #


def csv_bytes(headers: list[str], rows: list[dict[str, str]]) -> bytes:
    import io

    buf = io.StringIO(newline="")
    writer = csv.DictWriter(buf, fieldnames=headers, lineterminator="\n", quoting=csv.QUOTE_MINIMAL)
    writer.writeheader()
    writer.writerows(rows)
    return buf.getvalue().encode("utf-8")


def render_files(ds: Dataset) -> dict[str, bytes]:
    files = {filename: csv_bytes(headers, ds.tables[key]) for key, filename, headers, _ in FILE_SPECS}
    ref_headers = ["Site_Code__c", "Trial_Protocol_Number", "Enrollment_Target__c", "Expected_Screened_Count",
                   "Expected_Enrolled_Count", "Expected_Enrolled_Value", "Expected_Risk_Status"]
    files["reference/expected_site_counts.csv"] = csv_bytes(ref_headers, ds.expected_site_rows)
    return files


def build_manifest(ds: Dataset, profile: Profile, seed: int, as_of: date, files: dict[str, bytes]) -> bytes:
    trial_slots: Counter = Counter()
    site_trial = {r["Site_Code__c"]: r["Trial__r.Protocol_Number__c"] for r in ds.tables["sites_pass1"]}
    for r in ds.tables["participants"]:
        if r["Status__c"] in SLOT_STATUSES:
            trial_slots[site_trial[r["Site__r.Site_Code__c"]]] += 1
    manifest = {
        "generator_version": GENERATOR_VERSION,
        "profile": profile.name,
        "seed": seed,
        "as_of": as_of.isoformat(),
        "load_order": [filename for _, filename, _, _ in FILE_SPECS],
        "record_counts": {filename: len(ds.tables[key]) for key, filename, _, _ in FILE_SPECS},
        "sha256": {name: hashlib.sha256(data).hexdigest() for name, data in sorted(files.items())},
        "planted_scenarios": ds.planted,
        "trial_cap_check": {
            r["Protocol_Number__c"]: {
                "target_enrollment": int(r["Target_Enrollment__c"]),
                "expected_slot_consuming_participants": trial_slots[r["Protocol_Number__c"]],
                "ratio": round(trial_slots[r["Protocol_Number__c"]] / int(r["Target_Enrollment__c"]), 4),
            } for r in ds.tables["trials"]
        },
        "notes": [
            "Counts_Toward_Enrollment__c is intentionally not loaded; it is derived by Apex (Phase 8).",
            "Expected_* values describe what roll-ups and the Phase 9 risk batch should produce AFTER Apex exists.",
            "Reference files are for verification only and must not be loaded.",
        ],
    }
    return (json.dumps(manifest, indent=2, sort_keys=True, ensure_ascii=False) + "\n").encode("utf-8")


def write_outputs(out_dir: Path, files: dict[str, bytes]) -> None:
    (out_dir / "reference").mkdir(parents=True, exist_ok=True)
    for name, data in files.items():
        (out_dir / name).write_bytes(data)


def parse_args(argv: list[str] | None = None) -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="Generate deterministic synthetic TrialPulse CSV data (Phase 7). Local files only.",
        epilog="Examples:\n  python data/generate_data.py --profile small --seed 42 --as-of 2026-12-01\n"
               "  python data/generate_data.py --profile volume --seed 42 --as-of 2026-12-01",
        formatter_class=argparse.RawDescriptionHelpFormatter,
    )
    parser.add_argument("--profile", choices=sorted(PROFILES), default="small", help="dataset profile (default: small)")
    parser.add_argument("--seed", type=int, default=42, help="random seed (default: 42)")
    parser.add_argument("--as-of", dest="as_of", type=date.fromisoformat, default=date(2026, 12, 1),
                        help="as-of date, YYYY-MM-DD (default: 2026-12-01); all dates are relative to it")
    parser.add_argument("--output-root", type=Path, default=Path(__file__).resolve().parent,
                        help="directory that will contain <profile>/ (default: the folder holding this script)")
    parser.add_argument("--validate-only", action="store_true", help="generate and validate in memory; write nothing")
    parser.add_argument("--verify-determinism", action="store_true",
                        help="generate twice and require byte-identical output before writing")
    return parser.parse_args(argv)


def main(argv: list[str] | None = None) -> int:
    args = parse_args(argv)
    profile = PROFILES[args.profile]
    try:
        ds = generate(profile, args.seed, args.as_of)
        validate_dataset(ds, profile, args.as_of)
        files = render_files(ds)
        if args.verify_determinism:
            again = render_files(generate(profile, args.seed, args.as_of))
            if again != files:
                raise ValidationError(["[determinism] two runs with identical inputs produced different bytes"])
        files["reference/manifest.json"] = build_manifest(ds, profile, args.seed, args.as_of, files)
    except ValidationError as exc:
        print(f"VALIDATION FAILED ({len(exc.errors)} issue(s)); no files written:", file=sys.stderr)
        for line in exc.errors[:50]:
            print(f"  - {line}", file=sys.stderr)
        if len(exc.errors) > 50:
            print(f"  ... and {len(exc.errors) - 50} more", file=sys.stderr)
        return 1

    if args.validate_only:
        print(f"Validation passed for profile={profile.name} seed={args.seed} as-of={args.as_of} (nothing written).")
        return 0
    out_dir = args.output_root / profile.name
    write_outputs(out_dir, files)
    print(f"Profile={profile.name} seed={args.seed} as-of={args.as_of} -> {out_dir}")
    for _, filename, _, _ in FILE_SPECS:
        print(f"  {filename:<34} {len(ds.tables[next(k for k, f, _, _ in FILE_SPECS if f == filename)]):>7} rows")
    print("All validation checks passed.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
