#!/usr/bin/env python3
"""Assign or revoke a seat backed by an already settled or complimentary order."""

import argparse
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
    parser.add_argument("--account-id", required=True)
    parser.add_argument("--order", required=True, help="Unique, settled seat order reference")
    parser.add_argument("--revoke", action="store_true")
    args = parser.parse_args()

    if not re.fullmatch(r"[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}", args.account_id):
        parser.error("invalid Pleazyng account ID")
    if not re.fullmatch(r"[A-Za-z0-9_.:-]{8,120}", args.order):
        parser.error("invalid seat order reference")

    try:
        with args.credential.open("r", encoding="ascii") as credential:
            mode = stat.S_IMODE(os.fstat(credential.fileno()).st_mode)
            token = credential.read(100).strip()
        if mode & 0o077 or not re.fullmatch(r"[0-9a-f]{64}", token):
            parser.error("private 32-byte hex credential required")
        connection = AdminConnection("localhost", timeout=8)
        try:
            connection.request(
                "POST", "/account/v1/gift",
                body=json.dumps({"accountId": args.account_id, "order": args.order, "revoke": args.revoke}),
                headers={"Authorization": "Bearer " + token, "Content-Type": "application/json"},
            )
            result = connection.getresponse()
            if result.status != 204:
                parser.exit(1, f"Billing operator request failed with HTTP {result.status}.\n")
        finally:
            connection.close()
    except (OSError, ValueError, http.client.HTTPException):
        parser.exit(1, "Could not open the private billing socket or credential.\n")
    print("Seat revoked." if args.revoke else "Seat assigned.")


if __name__ == "__main__":
    main()
