#!/usr/bin/env python3
"""Assign or revoke a seat backed by an already settled or complimentary order."""

import argparse
import getpass
import http.client
import json
import os
from pathlib import Path
import re
import socket
import stat


class AdminConnection(http.client.HTTPConnection):
    def connect(self):
        self.sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        self.sock.settimeout(self.timeout)
        self.sock.connect("/run/pleazyng-billing/admin.sock")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--credential", type=Path, required=True,
                        help="Private credential file used by the billing unit")
    target = parser.add_mutually_exclusive_group(required=True)
    target.add_argument("--account-id")
    target.add_argument("--reissue-web", action="store_true",
                        help="Replace the claim link on an unclaimed paid web gift")
    parser.add_argument("--order", required=True, help="Unique, settled seat order reference")
    parser.add_argument("--revoke", action="store_true")
    args = parser.parse_args()

    uuid = r"[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}"
    if args.reissue_web:
        if args.revoke or not re.fullmatch(uuid, args.order):
            parser.error("reissue requires a web gift order ID without --revoke")
        recipient = getpass.getpass("Verified recipient email: ").strip()
        route = "/account/v1/gift-reissue"
        payload = {"order": args.order, "email": recipient}
    else:
        if not re.fullmatch(uuid, args.account_id):
            parser.error("invalid Pleazyng account ID")
        if not re.fullmatch(r"[A-Za-z0-9_.:-]{8,120}", args.order):
            parser.error("invalid seat order reference")
        route = "/account/v1/gift"
        payload = {"accountId": args.account_id, "order": args.order, "revoke": args.revoke}

    try:
        with args.credential.open("r", encoding="ascii") as credential:
            mode = stat.S_IMODE(os.fstat(credential.fileno()).st_mode)
            token = credential.read(100).strip()
        if mode & 0o077 or not re.fullmatch(r"[0-9a-f]{64}", token):
            parser.error("private 32-byte hex credential required")
        connection = AdminConnection("localhost", timeout=8)
        try:
            connection.request(
                "POST", route,
                body=json.dumps(payload),
                headers={"Authorization": "Bearer " + token, "Content-Type": "application/json"},
            )
            result = connection.getresponse()
            if result.status != 204:
                parser.exit(1, f"Billing operator request failed with HTTP {result.status}.\n")
        finally:
            connection.close()
    except (OSError, ValueError, http.client.HTTPException):
        parser.exit(1, "Could not open the private billing socket or credential.\n")
    print("Replacement gift email queued." if args.reissue_web else
          "Seat revoked." if args.revoke else "Seat assigned.")


if __name__ == "__main__":
    main()
