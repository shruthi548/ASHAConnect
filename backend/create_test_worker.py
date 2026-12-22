"""Create one interactive test ASHA worker account in the configured database.

Run from the project root with:
    python -m backend.create_test_worker
"""

from datetime import datetime, timezone
from getpass import getpass
from uuid import uuid4

from backend.database import get_client, get_database
from backend.security import hash_password


def _required_input(prompt: str) -> str:
    value = input(prompt).strip()
    if not value:
        raise ValueError("This field cannot be empty.")
    return value


def main() -> int:
    client = None
    print("Create a test ASHA worker account in the configured MongoDB database.")
    print("Choose an ASHA ID and phone number that are not already in use.\n")

    try:
        full_name = _required_input("Worker full name: ")
        phone_number = _required_input("Phone number: ")
        asha_id = _required_input("ASHA ID: ")

        password = getpass("New password (12 characters minimum): ")
        confirmation = getpass("Confirm new password: ")
        if len(password) < 12:
            print("Password was not accepted: use at least 12 characters.")
            return 1
        if password != confirmation:
            print("Password was not accepted: the entries did not match.")
            return 1

        db = get_database()
        client = get_client()
        db.command("ping")
        users = db["users"]

        existing = users.find_one(
            {
                "$or": [
                    {"phone_number": phone_number},
                    {"asha_id": asha_id},
                ]
            },
            {"_id": 1},
        )
        if existing is not None:
            print("Account was not created: the phone number or ASHA ID is already in use.")
            return 1

        now = datetime.now(timezone.utc).isoformat()
        user_document = {
            "id": str(uuid4()),
            "full_name": full_name,
            "phone_number": phone_number,
            "asha_id": asha_id,
            "role": "asha_worker",
            "password_hash": hash_password(password),
            "created_at": now,
            "updated_at": now,
            "deleted_at": None,
        }
        users.insert_one(user_document)
        print("Test ASHA worker account created successfully in the users collection.")
        print("Use the ASHA ID or phone number entered above to sign in.")
        return 0
    except (EOFError, KeyboardInterrupt):
        print("Account creation cancelled; no account was inserted.")
        return 130
    except ValueError as error:
        print(f"Account was not created: {error}")
        return 1
    except Exception:
        # Avoid displaying database diagnostics that could contain connection data.
        print("Account was not created. Check database connectivity and try again.")
        return 1
    finally:
        if client is not None:
            client.close()


if __name__ == "__main__":
    raise SystemExit(main())
