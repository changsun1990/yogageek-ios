import os
import secrets
import sys

import firebase_admin
from firebase_admin import auth, credentials, firestore

# Beta tester codes: each one gives one account YogaGeek Premium free, redeemed on yogatechie.com (the iPhone
# app picks it up from the same account). Codes live in beta_codes, which only the server can read.
# Uses the same serviceAccountKey.json as seed_poses.py, or the path in SERVICE_ACCOUNT_KEY.
#
#   python3 beta_codes.py create <who it's for> [...]   # one code per person, with a link to send them
#   python3 beta_codes.py list                          # every code, and who has used it
#   python3 beta_codes.py revoke <code>                 # the code stops working, and its tester loses beta access

COLLECTION = 'beta_codes'
REDEEM_LINK = 'https://yogatechie.com/#/premium?code='
# No 0/O, 1/I/L, so codes are easy to read out and type
ALPHABET = '23456789ABCDEFGHJKMNPQRSTUVWXYZ'
PREMIUM_STATUSES = {'trialing', 'active', 'past_due'}

firebase_admin.initialize_app(credentials.Certificate(os.environ.get('SERVICE_ACCOUNT_KEY', 'serviceAccountKey.json')))
db = firestore.client()


def new_code():
    """Like BETA-7KQ4-M2XP; stored without the dashes, as the server reads it"""
    chars = ''.join(secrets.choice(ALPHABET) for _ in range(8))
    return f"BETA-{chars[:4]}-{chars[4:]}"


def stored_id(code):
    return ''.join(c for c in code.upper() if c.isalnum())


def create(people):
    for person in people:
        code = new_code()
        # create() fails rather than overwriting if the code somehow exists already
        db.collection(COLLECTION).document(stored_id(code)).create({
            'code': code,
            'note': person,
            'createdAt': firestore.SERVER_TIMESTAMP,
            'redeemedBy': None,
            'revoked': False,
        })
        print(f"{person}: {code}  {REDEEM_LINK}{code}")


def list_codes():
    codes = sorted(db.collection(COLLECTION).stream(), key=lambda d: d.to_dict().get('createdAt') or 0)
    for snap in codes:
        data = snap.to_dict()
        if data.get('revoked'):
            state = 'revoked'
        elif data.get('redeemedBy'):
            try:
                who = auth.get_user(data['redeemedBy']).email or data['redeemedBy']
            except auth.UserNotFoundError:
                who = 'a deleted account'
            state = f"used by {who} on {data['redeemedAt']:%Y-%m-%d}"
        else:
            state = 'not used yet'
        print(f"{data.get('code', snap.id)}  {data.get('note', '')}  ({state})")
    print(f"\n{len(codes)} codes")


def revoke(code):
    ref = db.collection(COLLECTION).document(stored_id(code))
    snap = ref.get()
    if not snap.exists:
        sys.exit(f"No code {code}")
    ref.update({'revoked': True})
    uid = snap.to_dict().get('redeemedBy')
    billing = db.collection('billing').document(uid) if uid else None
    current = billing.get() if billing else None
    if current and current.exists:
        current = current.to_dict()
        # Premium stays only if they also have a running web subscription
        billing.update({
            'beta': False,
            'premium': bool(current.get('subscriptionId')) and current.get('status') in PREMIUM_STATUSES,
            'updatedAt': firestore.SERVER_TIMESTAMP,
        })
    print(f"Revoked {snap.to_dict().get('code', code)}" + (", and its tester's beta access ended" if uid else ""))


if __name__ == "__main__":
    command = sys.argv[1] if len(sys.argv) > 1 else ''
    if command == 'create' and len(sys.argv) > 2:
        create(sys.argv[2:])
    elif command == 'list':
        list_codes()
    elif command == 'revoke' and len(sys.argv) == 3:
        revoke(sys.argv[2])
    else:
        print("Usage: python3 beta_codes.py create <who it's for> [...] | list | revoke <code>")
