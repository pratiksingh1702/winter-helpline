"""Idempotent demo data seeder for Winter Helpline (all records tagged demo=True)."""

import argparse
import os
import sys
from datetime import datetime, timezone
from pathlib import Path

import boto3

LAYER_PATH = Path(__file__).resolve().parents[1] / "backend" / "layers" / "common" / "python"
if str(LAYER_PATH) not in sys.path:
    sys.path.insert(0, str(LAYER_PATH))

from wh_common.db import to_ddb  # noqa: E402
from wh_common.geo import encode_geohash  # noqa: E402


def _utc_now() -> str:
    return datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def _ensure_cognito_user(cognito, pool_id: str, email: str, password: str, group: str | None) -> str:
    try:
        resp = cognito.admin_get_user(UserPoolId=pool_id, Username=email)
        sub = next(a["Value"] for a in resp["UserAttributes"] if a["Name"] == "sub")
    except cognito.exceptions.UserNotFoundException:
        resp = cognito.admin_create_user(
            UserPoolId=pool_id,
            Username=email,
            UserAttributes=[
                {"Name": "email", "Value": email},
                {"Name": "email_verified", "Value": "true"},
            ],
            MessageAction="SUPPRESS",
        )
        cognito.admin_set_user_password(
            UserPoolId=pool_id, Username=email, Password=password, Permanent=True
        )
        sub = next(a["Value"] for a in resp["User"]["Attributes"] if a["Name"] == "sub")

    if group:
        cognito.admin_add_user_to_group(UserPoolId=pool_id, Username=email, GroupName=group)
    return sub


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--region", default="ap-south-1")
    parser.add_argument("--stage", default="dev")
    parser.add_argument("--user-pool-id", required=True)
    args = parser.parse_args()

    ddb = boto3.resource("dynamodb", region_name=args.region)
    cognito = boto3.client("cognito-idp", region_name=args.region)
    now = _utc_now()

    op_pw = os.environ["DEMO_OP_PASSWORD"]
    ngo_pw = os.environ["DEMO_NGO_PASSWORD"]
    user_pw = os.environ["DEMO_USER_PASSWORD"]

    op_sub = _ensure_cognito_user(cognito, args.user_pool_id, "operator-demo@winterhelpline.example", op_pw, "operator")
    ngo1_sub = _ensure_cognito_user(cognito, args.user_pool_id, "ngo1-demo@winterhelpline.example", ngo_pw, "ngo")
    ngo2_sub = _ensure_cognito_user(cognito, args.user_pool_id, "ngo2-demo@winterhelpline.example", ngo_pw, "ngo")
    ngo_pend_sub = _ensure_cognito_user(cognito, args.user_pool_id, "ngo-pending@winterhelpline.example", ngo_pw, "user")
    user_sub = _ensure_cognito_user(cognito, args.user_pool_id, "donor-demo@winterhelpline.example", user_pw, "user")

    print("=== DEMO COGNITO ACCOUNTS SEEDED (passwords from env) ===")
    print("Operator:    operator-demo@winterhelpline.example ($DEMO_OP_PASSWORD)")
    print("NGO 1:       ngo1-demo@winterhelpline.example ($DEMO_NGO_PASSWORD)")
    print("NGO 2:       ngo2-demo@winterhelpline.example ($DEMO_NGO_PASSWORD)")
    print("NGO Pending: ngo-pending@winterhelpline.example ($DEMO_NGO_PASSWORD)")
    print("Donor/User:  donor-demo@winterhelpline.example ($DEMO_USER_PASSWORD)")

    parties_tbl = ddb.Table(f"wh-parties-{args.stage}")
    parties = [
        {
            "party_id": "DEMO_NGO_SEVA_BUSSTAND",
            "type": "NGO",
            "verification_status": "APPROVED",
            "name": "Demo Seva Trust (fictional)",
            "org_registration_info": "Fictional demo NGO near Bus Stand",
            "contact_phone": "+919800000001",
            "email": "ngo1-demo@winterhelpline.example",
            "cognito_sub": ngo1_sub,
            "lat": 30.8985,
            "lon": 75.8460,
            "geohash5": encode_geohash(30.8985, 75.8460, 5),
            "service_radius_km": 10.0,
            "needs_served": ["SHELTER", "BLANKET", "FOOD", "MEDICAL"],
            "capacity_open_slots": 6,
            "available": True,
            "fcm_tokens": [],
            "score_components": {
                "n": 8,
                "median_seconds_to_claim": 140,
                "claim_rate": 0.85,
                "resolution_rate": 0.88,
                "recipient_confirmation_rate": 0.88,
                "insufficient_data": False,
            },
            "created_at": now,
            "demo": True,
        },
        {
            "party_id": "DEMO_NGO_RAHAT_CLOCKTOWER",
            "type": "NGO",
            "verification_status": "APPROVED",
            "name": "Demo Rahat Foundation (fictional)",
            "org_registration_info": "Fictional demo NGO near Clock Tower",
            "contact_phone": "+919800000002",
            "email": "ngo2-demo@winterhelpline.example",
            "cognito_sub": ngo2_sub,
            "lat": 30.9110,
            "lon": 75.8535,
            "geohash5": encode_geohash(30.9110, 75.8535, 5),
            "service_radius_km": 12.0,
            "needs_served": ["SHELTER", "BLANKET", "FOOD", "CLOTHING"],
            "capacity_open_slots": 4,
            "available": True,
            "fcm_tokens": [],
            "score_components": {"n": 3, "claim_rate": 0.5, "insufficient_data": True},
            "created_at": now,
            "demo": True,
        },
        {
            "party_id": "DEMO_NGO_MODELTOWN",
            "type": "NGO",
            "verification_status": "APPROVED",
            "name": "Demo Model Town Care (fictional)",
            "org_registration_info": "Fictional demo NGO in Model Town",
            "contact_phone": "+919800000003",
            "email": "ngo3-demo@winterhelpline.example",
            "lat": 30.8852,
            "lon": 75.8435,
            "geohash5": encode_geohash(30.8852, 75.8435, 5),
            "service_radius_km": 8.0,
            "needs_served": ["BLANKET", "FOOD", "HEATING_FUEL"],
            "capacity_open_slots": 5,
            "available": True,
            "fcm_tokens": [],
            "score_components": {"n": 6, "median_seconds_to_claim": 210, "claim_rate": 0.75, "resolution_rate": 0.8, "recipient_confirmation_rate": 0.8, "insufficient_data": False},
            "created_at": now,
            "demo": True,
        },
        {
            "party_id": "DEMO_NGO_PENDING",
            "type": "NGO",
            "verification_status": "PENDING",
            "name": "Demo Pending Helpers (fictional)",
            "org_registration_info": "Pending manual review",
            "contact_phone": "+919800000004",
            "email": "ngo-pending@winterhelpline.example",
            "cognito_sub": ngo_pend_sub,
            "lat": 30.9010,
            "lon": 75.8573,
            "geohash5": encode_geohash(30.9010, 75.8573, 5),
            "service_radius_km": 10.0,
            "needs_served": ["BLANKET", "FOOD"],
            "capacity_open_slots": 3,
            "available": True,
            "fcm_tokens": [],
            "score_components": {"n": 0, "insufficient_data": True},
            "created_at": now,
            "demo": True,
        },
        {
            "party_id": "DEMO_VOL_1",
            "type": "VOLUNTEER",
            "verification_status": "APPROVED",
            "name": "Demo Volunteer Aman (fictional)",
            "lat": 30.8975,
            "lon": 75.8446,
            "geohash5": encode_geohash(30.8975, 75.8446, 5),
            "needs_served": ["BLANKET", "FOOD"],
            "available": True,
            "fcm_tokens": [],
            "created_at": now,
            "demo": True,
        },
        {
            "party_id": "DEMO_DONOR_1",
            "type": "DONOR",
            "verification_status": "APPROVED",
            "name": "Demo Donor Priya (fictional)",
            "cognito_sub": user_sub,
            "lat": 30.8856,
            "lon": 75.8225,
            "geohash5": encode_geohash(30.8856, 75.8225, 5),
            "needs_served": ["BLANKET", "CLOTHING"],
            "available": True,
            "fcm_tokens": [],
            "created_at": now,
            "demo": True,
        },
    ]
    for p in parties:
        parties_tbl.put_item(Item=to_ddb(p))

    campaigns_tbl = ddb.Table(f"wh-campaigns-{args.stage}")
    campaigns_tbl.put_item(
        Item=to_ddb(
            {
                "campaign_id": "DEMO_CAMP_BLANKETS_2026",
                "ngo_id": "DEMO_NGO_SEVA_BUSSTAND",
                "title": "Ludhiana Night Blanket Drive (Demo)",
                "need_type": "BLANKET",
                "goal_qty": 100,
                "unit": "blankets",
                "start_date": "2026-12-17",
                "end_date": "2027-01-15",
                "status": "ACTIVE",
                "demo": True,
            }
        )
    )
    print(f"Seeded {len(parties)} demo parties and 1 demo campaign (op_sub={op_sub}).")


if __name__ == "__main__":
    main()
