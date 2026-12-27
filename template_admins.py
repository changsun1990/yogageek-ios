import os
import sys

import firebase_admin
from firebase_admin import auth, credentials

# The accounts that can change YogaGeek's templates from the app and the website (Edit and New Template in the
# Templates tab). They're marked with the admin custom claim, which the Firestore rules check before a template is
# saved. Uses the same serviceAccountKey.json as seed_poses.py, or the path in SERVICE_ACCOUNT_KEY.
#
#   python3 template_admins.py list             # the accounts marked as admins
#   python3 template_admins.py add <email>      # lets the account edit templates
#   python3 template_admins.py remove <email>   # stops it
#
# The app and the website check when someone signs in or opens them, so a change shows up the next time they do.

CLAIM = 'admin'


def set_admin(email, is_admin):
    try:
        user = auth.get_user_by_email(email)
    except auth.UserNotFoundError:
        sys.exit(f"No YogaGeek account with the email {email}")
    # Other claims the account has stay as they are
    claims = dict(user.custom_claims or {})
    if is_admin:
        claims[CLAIM] = True
    else:
        claims.pop(CLAIM, None)
    auth.set_custom_user_claims(user.uid, claims or None)
    print(f"{email} ({user.uid}) {'can' if is_admin else 'can no longer'} edit templates.")


def main():
    firebase_admin.initialize_app(credentials.Certificate(os.environ.get('SERVICE_ACCOUNT_KEY', 'serviceAccountKey.json')))
    command = sys.argv[1] if len(sys.argv) > 1 else ''

    if command == 'list':
        admins = [u for u in auth.list_users().iterate_all() if (u.custom_claims or {}).get(CLAIM)]
        for user in admins:
            print(f"{user.email}  ({user.uid})")
        print(f"{len(admins)} {'admin' if len(admins) == 1 else 'admins'}")
    elif command in ('add', 'remove') and len(sys.argv) == 3:
        set_admin(sys.argv[2].strip(), command == 'add')
    else:
        sys.exit("Usage: python3 template_admins.py list | add <email> | remove <email>")


if __name__ == '__main__':
    main()
