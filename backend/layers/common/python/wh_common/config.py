"""Environment configuration and SSM parameter helpers."""

import os
from functools import lru_cache
import boto3


def get_env(name: str, default: str = "") -> str:
    return os.environ.get(name, default)


def get_int_env(name: str, default: int) -> int:
    val = os.environ.get(name)
    if val is None or val == "":
        return default
    return int(val)


def get_float_env(name: str, default: float) -> float:
    val = os.environ.get(name)
    if val is None or val == "":
        return default
    return float(val)


def get_bool_env(name: str, default: bool = False) -> bool:
    val = os.environ.get(name)
    if val is None or val == "":
        return default
    return val.strip().lower() in ("1", "true", "yes", "on")


@lru_cache(maxsize=16)
def get_ssm_parameter(param_name: str, with_decryption: bool = True) -> str:
    """Fetch and cache an SSM parameter value."""
    if not param_name:
        raise ValueError("SSM parameter name is empty")
    ssm = boto3.client("ssm", region_name=get_env("AWS_REGION", "ap-south-1"))
    resp = ssm.get_parameter(Name=param_name, WithDecryption=with_decryption)
    return resp["Parameter"]["Value"]
