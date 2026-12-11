const { getFirestore, FieldValue } = require("firebase-admin/firestore");

// Firestore's error code for updating a document that no longer exists
const NOT_FOUND = 5;

/**
 * Deletes everything a user saved: their profile, private sequences and groups, the sequences and
 * discussions they shared (with every comment under them), their comments and replies on other
 * people's, their likes and saves, and their subscription record. Safe to run again if it stops partway.
 */
async function deleteUserData(uid) {
  const db = getFirestore();
  const profileRef = db.collection("users").doc(uid);
  const profile = (await profileRef.get()).data() ?? {};

  // What they own, with everything under it (comments on their shared sequences, replies to their posts)
  const owned = [
    ["user_sequences", "userId"],
    ["user_groups", "userId"],
    ["shared_sequences", "authorId"],
    ["posts", "authorId"],
  ];
  for (const [collection, ownerField] of owned) {
    const snapshot = await db.collection(collection).where(ownerField, "==", uid).get();
    await Promise.all(snapshot.docs.map((doc) => db.recursiveDelete(doc.ref)));
  }

  // What they wrote on other people's sequences and discussions
  await deleteContributions(db, "shared_sequences", "comments", "commentsCount", uid);
  await deleteContributions(db, "posts", "replies", "repliesCount", uid);

  // Their likes and saves stop counting. The lists are cleared first so a retry can't count them off twice.
  if (profile.likedSequenceIds || profile.savedSequenceIds || profile.likedPostIds) {
    await profileRef.update({ likedSequenceIds: [], savedSequenceIds: [], likedPostIds: [] });
  }
  const marks = [
    ["shared_sequences", profile.likedSequenceIds, "likesCount"],
    ["shared_sequences", profile.savedSequenceIds, "savesCount"],
    ["posts", profile.likedPostIds, "likesCount"],
  ];
  await Promise.all(marks.flatMap(([collection, ids, counter]) =>
    (ids ?? []).map((id) => decrement(db.collection(collection).doc(id), counter, 1))));

  await db.recursiveDelete(profileRef);
  // Their subscription record; the Stripe customer itself is removed before this runs
  await db.recursiveDelete(db.collection("billing").doc(uid));
}

/**
 * Deletes the user's comments under every document of a collection, with the replies to them (the app
 * only shows a reply under its comment), and lowers that document's counter by what was removed.
 */
async function deleteContributions(db, collection, subcollection, counter, uid) {
  const parents = await db.collection(collection).select().get();
  await Promise.all(parents.docs.map(async (parent) => {
    const comments = parent.ref.collection(subcollection);
    const mine = (await comments.where("authorId", "==", uid).get()).docs;
    if (mine.length === 0) return;

    const ids = mine.map((doc) => doc.id);
    const replies = [];
    for (let i = 0; i < ids.length; i += 30) { // the most an "in" filter takes
      replies.push(...(await comments.where("parentCommentId", "in", ids.slice(i, i + 30)).get()).docs);
    }

    // One batch, so the comments and the count change together
    const removed = new Map([...mine, ...replies].map((doc) => [doc.id, doc.ref]));
    const batch = db.batch();
    removed.forEach((ref) => batch.delete(ref));
    batch.update(parent.ref, { [counter]: FieldValue.increment(-removed.size) });
    await batch.commit();
  }));
}

async function decrement(ref, counter, amount) {
  try {
    await ref.update({ [counter]: FieldValue.increment(-amount) });
  } catch (error) {
    if (error.code !== NOT_FOUND) throw error; // already deleted, nothing left to count
  }
}

module.exports = { deleteUserData };
