"""DynamoDB table accessors and float->Decimal conversion."""

from decimal import Decimal
from typing import Any
import boto3
from wh_common.config import get_env


def to_ddb(value: Any) -> Any:
    """Recursively convert floats to Decimal for DynamoDB."""
    if isinstance(value, float):
        return Decimal(str(value))
    if isinstance(value, dict):
        return {k: to_ddb(v) for k, v in value.items() if v is not None}
    if isinstance(value, list):
        return [to_ddb(v) for v in value]
    return value


def _resource():
    return boto3.resource("dynamodb", region_name=get_env("AWS_REGION", "ap-south-1"))


def tickets_table():
    return _resource().Table(get_env("TICKETS_TABLE", "wh-tickets-dev"))


def parties_table():
    return _resource().Table(get_env("PARTIES_TABLE", "wh-parties-dev"))


def offers_table():
    return _resource().Table(get_env("OFFERS_TABLE", "wh-offers-dev"))


def events_table():
    return _resource().Table(get_env("EVENTS_TABLE", "wh-events-dev"))


def campaigns_table():
    return _resource().Table(get_env("CAMPAIGNS_TABLE", "wh-campaigns-dev"))


def pledges_table():
    return _resource().Table(get_env("PLEDGES_TABLE", "wh-pledges-dev"))


def pins_table():
    return _resource().Table(get_env("PINS_TABLE", "wh-pins-dev"))
