import json
import os
import sys

import firebase_admin
from firebase_admin import credentials, firestore

# YogaGeek's ready-made sequences, shown in the Templates tab of the app and the website. Admins (see
# template_admins.py) change them in the app or on the website, so Firestore has the latest; sequence_templates.json
# is a copy kept with the code. This checks every pose is in the pose library, then saves the file's templates to
# sequence_templates, which anyone can read. Uses the same serviceAccountKey.json as seed_poses.py, or the path in
# SERVICE_ACCOUNT_KEY.
#
#   python3 seed_templates.py              # checks the templates and shows what would be saved
#   python3 seed_templates.py --write      # saves them (a template removed from the JSON is left alone)
#   python3 seed_templates.py --export     # copies the templates in Firestore into the JSON
#
# Saving leaves alone a template that was changed or deleted in the app since, so edits made there aren't lost:
# --export first to bring them into the JSON, or add --force to overwrite them with the JSON's version.
#
# A section's poses are pose ids, or, once an admin has changed them pose by pose in the app or on the website,
# entries like a sequence's (a name of its own, a duration, repeats, flipped). A section with a time of its own, or
# poses with durations, takes that long; the others share what's left of the template's minutes by how many poses
# practice goes through, so it moves at an even pace. The app and the website split them the same way.

COLLECTION = 'sequence_templates'
POSES = 'new_poses'
FILE = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'sequence_templates.json')
# Section times are rounded to this many seconds
STEP = 15


def pose_id(pose):
    return pose if isinstance(pose, str) else pose.get('poseId')


def times(item):
    """How many times a pose comes in a row, or a section goes round"""
    return item.get('repetitions') or 1 if isinstance(item, dict) else 1


def passes(pose):
    """How many times practice goes through a pose: its repeats, on each side when it works both"""
    both = isinstance(pose, dict) and pose.get('side') in ('right-left', 'left-right')
    return times(pose) * (2 if both else 1)


def section_time(s):
    """A section's own time, or its poses' durations, over all its rounds; None when it has neither"""
    entries = [p for p in s['poses'] if isinstance(p, dict)]
    if s.get('sectionDuration') is not None:
        return s['sectionDuration'] * times(s)
    if any(p.get('duration') is not None for p in entries):
        return sum((p.get('duration') or 0) * passes(p) for p in entries) * times(s)
    return None


def share(counts, total):
    """Splits the seconds by count; the largest count takes what rounding leaves"""
    if not sum(counts):
        return [0 for _ in counts]
    seconds = [round(total * c / sum(counts) / STEP) * STEP for c in counts]
    seconds[counts.index(max(counts))] += total - sum(seconds)
    return seconds


def section_seconds(sections, minutes):
    """Each section's time: its own, or a share of what the timed sections leave of the minutes"""
    timed = [section_time(s) for s in sections]
    untimed = [i for i, t in enumerate(timed) if t is None]
    left = max(0, minutes * 60 - sum(t for t in timed if t is not None))
    shares = share([sum(passes(p) for p in sections[i]['poses']) * times(sections[i]) for i in untimed], left)
    seconds = [t or 0 for t in timed]
    for i, sec in zip(untimed, shares):
        seconds[i] = sec
    return seconds


def section_data(s, seconds=None):
    """A section as Firestore and the JSON keep it, with its rounds and time when it has them"""
    data = {'name': s.get('name', ''), 'poses': s.get('poses', [])}
    if seconds is not None:
        data = {'name': data['name'], 'seconds': seconds, 'poses': data['poses']}
    for key in ('sectionDuration', 'repetitions', 'switchSides'):
        if s.get(key) is not None:
            data[key] = s[key]
    return data


def content(t):
    """A template's name, details and poses, without section times or bookkeeping, to compare the JSON with Firestore"""
    return (t.get('name'), t.get('description', ''), t.get('goal', ''), t.get('minutes'), t.get('level', ''),
            [(s.get('name', ''), list(s.get('poses', [])), s.get('sectionDuration'), s.get('repetitions'),
              s.get('switchSides', False)) for s in t.get('sections', [])])


def export(db):
    docs = sorted(db.collection(COLLECTION).stream(), key=lambda doc: doc.to_dict().get('order', 0))
    templates = []
    for doc in docs:
        t = doc.to_dict()
        # Deleted in the app
        if t.get('hidden'):
            continue
        templates.append({
            'id': doc.id,
            'name': t['name'],
            'goal': t.get('goal', ''),
            'minutes': t.get('minutes', 0),
            'level': t.get('level', ''),
            'description': t.get('description', ''),
            'sections': [section_data(s) for s in t.get('sections', [])],
        })
    with open(FILE, 'w') as f:
        f.write(json.dumps(templates, indent=2, ensure_ascii=False) + '\n')
    print(f"Copied {len(templates)} templates from {COLLECTION} into sequence_templates.json.")


def main():
    write = '--write' in sys.argv
    force = '--force' in sys.argv

    firebase_admin.initialize_app(credentials.Certificate(os.environ.get('SERVICE_ACCOUNT_KEY', 'serviceAccountKey.json')))
    db = firestore.client()
    if '--export' in sys.argv:
        export(db)
        return

    with open(FILE) as f:
        templates = json.load(f)
    pose_ids = {doc.id for doc in db.collection(POSES).select([]).stream()}

    ids = [t['id'] for t in templates]
    duplicates = {i for i in ids if ids.count(i) > 1}
    missing = [(t['id'], pose_id(p)) for t in templates for s in t['sections'] for p in s['poses'] if pose_id(p) not in pose_ids]
    if duplicates or missing:
        sys.exit(f"Duplicate templates: {sorted(duplicates)}\nPoses not in the library: {missing}")

    live = {doc.id: doc.to_dict() for doc in db.collection(COLLECTION).stream()}
    batch = db.batch()
    saved = 0
    kept = []
    for order, t in enumerate(templates):
        current = live.get(t['id'])
        if current and not force:
            if current.get('hidden'):
                kept.append(f"{t['name']} (deleted in the app)")
                continue
            if current.get('editedInApp') and content(current) != content(t):
                kept.append(f"{t['name']} (changed in the app)")
                continue
        seconds = section_seconds(t['sections'], t['minutes'])
        batch.set(db.collection(COLLECTION).document(t['id']), {
            'name': t['name'],
            'description': t['description'],
            'goal': t['goal'],
            'minutes': t['minutes'],
            'level': t['level'],
            'order': order,
            # Shown to everyone or still in review, as an admin left it in the app
            'published': bool(current and current.get('published')),
            'sections': [section_data(s, sec) for s, sec in zip(t['sections'], seconds)],
            'updatedAt': firestore.SERVER_TIMESTAMP,
        })
        saved += 1
        poses = sum(len(s['poses']) for s in t['sections'])
        print(f"{t['minutes']:>2} min  {poses:>2} poses  {t['goal']:<22} {t['name']}")

    if kept:
        print("\nLeft alone, so the app's version isn't lost (--export to copy it into the JSON, or --force to overwrite it):")
        for line in kept:
            print(f"  {line}")

    if write:
        batch.commit()
        print(f"\nSaved {saved} templates to {COLLECTION}.")
    else:
        print(f"\n{saved} templates look good. Run with --write to save them.")


if __name__ == '__main__':
    main()
