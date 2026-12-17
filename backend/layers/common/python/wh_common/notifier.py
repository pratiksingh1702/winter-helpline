"""Notification abstraction: LogNotifier (Phases 1-5) and FcmNotifier (Phase 6+)."""

import json
from typing import Any
from wh_common.config import get_env
from wh_common.logging_utils import get_logger, log_event

logger = get_logger(__name__)


class BaseNotifier:
    def send(self, party: dict[str, Any], title: str, body: str, data: dict[str, Any]) -> bool:
        raise NotImplementedError


class LogNotifier(BaseNotifier):
    def send(self, party: dict[str, Any], title: str, body: str, data: dict[str, Any]) -> bool:
        log_event(
            logger,
            "Notification dispatched (log mode)",
            party_id=party.get("party_id"),
            party_type=party.get("type"),
            title=title,
            body=body,
            data=data,
        )
        return True


class FcmNotifier(BaseNotifier):
    def send(self, party: dict[str, Any], title: str, body: str, data: dict[str, Any]) -> bool:
        import boto3

        tokens = party.get("fcm_tokens") or []
        if not tokens:
            return False
        sns = boto3.client("sns", region_name=get_env("AWS_REGION", "ap-south-1"))
        platform_arn = get_env("SNS_PLATFORM_APP_ARN")
        if not platform_arn:
            return LogNotifier().send(party, title, body, data)
        sent = False
        for tok in tokens:
            try:
                ep = sns.create_platform_endpoint(PlatformApplicationArn=platform_arn, Token=tok)
                payload = json.dumps(
                    {
                        "GCM": json.dumps(
                            {
                                "notification": {"title": title, "body": body},
                                "data": {k: str(v) for k, v in data.items()},
                            }
                        )
                    }
                )
                sns.publish(
                    TargetArn=ep["EndpointArn"],
                    Message=payload,
                    MessageStructure="json",
                )
                sent = True
            except Exception as exc:
                log_event(logger, "FCM push failed", party_id=party.get("party_id"), error=type(exc).__name__)
        return sent


def get_notifier() -> BaseNotifier:
    mode = get_env("NOTIFIER_MODE", "log").lower()
    if mode == "fcm":
        return FcmNotifier()
    return LogNotifier()
