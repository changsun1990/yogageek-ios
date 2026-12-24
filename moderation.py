import os
import sys

import firebase_admin
from firebase_admin import auth, credentials, firestore

# Reports of community content from the iPhone app. App Review expects them handled within 24 hours: remove what
# breaks the community guidelines, and remove people who post it. Reports live in reports, which only the server
# can read. Uses the same serviceAccountKey.json as seed_poses.py, or the path in SERVICE_ACCOUNT_KEY.
#
#   python3 moderation.py list [--all]       # open reports, newest first (--all includes handled ones)
#   python3 moderation.py dismiss <report>   # nothing wrong; the report is closed
#   python3 moderation.py remove <report>    # deletes the reported content, closing every report of it
#   python3 moderation.py ban <user id>      # turns off their account and deletes everything they posted
#   python3 moderation.py unban <user id>    # turns their account back on (what was deleted stays deleted)

REPORTS = 'reports'
# Where each kind of content keeps the count that goes down when one is deleted
PARENT_COUNTERS = {'comment': 'commentsCount', 'reply': 'repliesCount'}

firebase_admin.initialize_app(credentials.Certificate(os.environ.get('SERVICE_ACCOUNT_KEY', 'serviceAccountKey.json')))
db = firestore.client()


def get_report(report_id):
    snap = db.collection(REPORTS).document(report_id).get()
    if not snap.exists:
        sys.exit(f"No report {report_id}")
    return snap


def close_reports(path, status):
    """Closes every open report of the content at path"""
    for snap in db.collection(REPORTS).where(filter=firestore.FieldFilter('path', '==', path)).where(filter=firestore.FieldFilter('status', '==', 'open')).stream():
        snap.reference.update({'status': status, 'handledAt': firestore.SERVER_TIMESTAMP})


def delete_content(path, kind):
    ref = db.document(path)
    if not ref.get().exists:
        return False
    ref.delete()
    counter = PARENT_COUNTERS.get(kind)
    if counter:
        parent = ref.parent.parent
        if parent.get().exists:
            parent.update({counter: firestore.Increment(-1)})
    return True


def list_reports(include_handled):
    reports = db.collection(REPORTS).stream()
    reports = [r for r in reports if include_handled or r.to_dict().get('status') == 'open']
    reports.sort(key=lambda r: r.to_dict().get('createdAt') or 0, reverse=True)
    for snap in reports:
        data = snap.to_dict()
        when = data['createdAt'].strftime('%Y-%m-%d %H:%M UTC') if data.get('createdAt') else 'just now'
        still_there = db.document(data['path']).get().exists if data.get('path') else False
        print(f"{snap.id}  [{data.get('status')}]  {when}")
        print(f"  {data.get('kind')} by {data.get('authorName')} ({data.get('authorId')})"
              f"{'' if still_there else '  (already deleted)'}")
        print(f"  Reason: {data.get('reason')}" + (f": {data['details']}" if data.get('details') else ''))
        text = (data.get('text') or '').replace('\n', ' / ')
        print(f"  \"{text[:300]}{'...' if len(text) > 300 else ''}\"\n")
    print(f"{len(reports)} {'reports' if include_handled else 'open reports'}")


def dismiss(report_id):
    snap = get_report(report_id)
    snap.reference.update({'status': 'dismissed', 'handledAt': firestore.SERVER_TIMESTAMP})
    print(f"Dismissed {report_id}")


def remove(report_id):
    data = get_report(report_id).to_dict()
    deleted = delete_content(data['path'], data.get('kind'))
    close_reports(data['path'], 'removed')
    print(f"{'Deleted' if deleted else 'Already deleted:'} {data.get('kind')} by {data.get('authorName')}, and closed its reports")


def ban(uid):
    try:
        user = auth.get_user(uid)
    except auth.UserNotFoundError:
        sys.exit(f"No account {uid}")
    who = user.email or user.display_name or uid
    if input(f"Turn off {who}'s account and delete everything they posted? [y/N] ").strip().lower() != 'y':
        sys.exit("Nothing changed")
    auth.update_user(uid, disabled=True)
    # Signs them out everywhere within the hour, when their sign-in next refreshes
    auth.revoke_refresh_tokens(uid)

    deleted = 0
    for collection, kind, children, child_kind in [('shared_sequences', 'sharedSequence', 'comments', 'comment'),
                                                   ('posts', 'post', 'replies', 'reply')]:
        for parent in db.collection(collection).stream():
            for child in parent.reference.collection(children).where(filter=firestore.FieldFilter('authorId', '==', uid)).stream():
                path = child.reference.path
                if parent.to_dict().get('authorId') != uid:
                    delete_content(path, child_kind)
                else:
                    child.reference.delete()
                close_reports(path, 'removed')
                deleted += 1
            if parent.to_dict().get('authorId') == uid:
                parent.reference.delete()
                close_reports(parent.reference.path, 'removed')
                deleted += 1
    print(f"Turned off {who}'s account and deleted {deleted} things they posted")


def unban(uid):
    auth.update_user(uid, disabled=False)
    print(f"Turned {uid}'s account back on")


if __name__ == "__main__":
    command = sys.argv[1] if len(sys.argv) > 1 else ''
    if command == 'list':
        list_reports('--all' in sys.argv[2:])
    elif command == 'dismiss' and len(sys.argv) == 3:
        dismiss(sys.argv[2])
    elif command == 'remove' and len(sys.argv) == 3:
        remove(sys.argv[2])
    elif command == 'ban' and len(sys.argv) == 3:
        ban(sys.argv[2])
    elif command == 'unban' and len(sys.argv) == 3:
        unban(sys.argv[2])
    else:
        print("Usage: python3 moderation.py list [--all] | dismiss <report> | remove <report> | ban <user id> | unban <user id>")
