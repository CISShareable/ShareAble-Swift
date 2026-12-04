# ShareAble — Security & Privacy Notes

## Status (updated 2026-11-30)

| # | Issue | Status |
|---|---|---|
| 1 | Firestore rules open / test mode | **Fixed in repo** — `firestore.rules`. Not live until deployed. |
| 2 | Any user can modify others' items/ratings | **Fixed in repo** — per-role rules in `firestore.rules`; rating aggregate no longer stored on profiles. |
| 3 | CIS-only sign-up bypassable, no verification | **Fixed** — exact-domain check, verification email + in-app gate, and rules require a verified CIS email. |
| 4 | Email/phone visible to every user | **Fixed** — phone removed entirely; email no longer stored in the public profile. Existing docs are cleaned when each user next signs in (see "Remaining"). |
| 5 | Profile email editable | **Fixed** — email field removed from Edit Profile; rules block it. |
| 6 | Image URLs can point anywhere | **Fixed** — app only loads URLs from our Storage bucket; rules enforce the same prefix. |
| 7 | Storage unrestricted | **Fixed in repo** — `storage.rules` (own folder only, images < 5 MB); app downscales and deletes replaced profile photos. |
| 8–12 | Medium items | Open — see below. |
| 13 | Privacy policy inaccurate | **Fixed** — rewritten in English and 繁體中文. |

### Deploy (required — nothing above is enforced until this is done)
```
npm install -g firebase-tools
firebase login
firebase deploy --only firestore:rules,storage
```
(`firebase.json` and `.firebaserc` in this folder point at project `shareable-37f85`.) Test first in the Firebase console's Rules Playground or the emulator if you can.

### Remaining after deploy
- **Existing user documents** still contain `email`/`phone` until that user signs in to the new app version. To scrub everyone now, run a one-off Admin SDK script that deletes those fields from every `users/*` doc.
- **Unverified accounts** (including any created before this change) are blocked at the "Verify your email" screen until they verify. Non-CIS accounts can no longer sign in at all.
- **The legacy web app (`[legacy] cis3`) is incompatible with the new rules** (it writes unrestricted fields and rating aggregates). Retire it.
- Items 8–12 below (App Check, query efficiency/rate limits, reporting, password policy, denormalized usernames — the last is now checked by the rules on create/reserve).


### Testing the rules locally (no live data touched)
1. `firebase emulators:start` in this folder (needs Java). For uploads to work in the emulator, temporarily change the URL prefix in `isTrustedImageUrl` (firestore.rules) to `^http://127[.]0[.]0[.]1:9199/v0/b/...`; don't deploy that copy.
2. Run the app from Xcode with the environment variable `USE_FIREBASE_EMULATOR=1` (Scheme › Run › Arguments). Debug builds only.
3. Verification emails appear at `http://127.0.0.1:9099/emulator/v1/projects/shareable-37f85/oobCodes`; open the link to verify.

Tested 2026-11-30 with two accounts (English + 繁體中文): sign-up, verification, login/logout, upload, reserve, cancel, close, rate, profiles, search and all settings pages, plus 38 direct-API rule checks: 34 abuse attempts (all blocked) and 4 legitimate actions (all allowed).

---

## Handling reports (App Store Guideline 1.2)

Users can report a listing or a user from the ••• menu, and block users.
Reports land in the Firestore `reports` collection (clients can create them
but never read, edit or delete them). Apple expects action within 24 hours.

- Check `reports` in the Firebase console at least once a day; filter
  `status == "open"`. Notifications: consider a Cloud Function or a
  scheduled export that emails shareable@cis.edu.hk.
- For each report, look at `targetType` / `targetId` (item or user) and
  `targetUserId` (the owner).
- If it breaks the Community Standards: delete the listing in `items`
  (and its photo in Storage), and for repeat or serious cases disable the
  user in Firebase Console › Authentication (Disable account). Tell the
  school if it involves safety or bullying.
- Set the report's `status` to `"resolved"` (or `"dismissed"`) in the
  console and add a `resolution` note.
- Reporters' identities are never shown to the reported user.

## Original review

Review date: 2026-11-30. Scope: the Swift app in this repo, plus `firestore.rules` from the legacy `[legacy] cis3` project. The Firestore and Storage rules that are actually deployed were **not** visible, so check the Firebase console against everything below.

The main issue: **every permission check in this app runs only in the client.** The app talks straight to Firestore and Storage, so anyone with an account (or the public API key) can skip the UI and call Firebase directly. Your Firebase Security Rules are the only real protection, and right now they are either missing or wide open.

## Critical

### 1. Firestore rules are in test mode (or unknown)
`[legacy] cis3/firestore.rules` contains:
```
match /{document=**} { allow read, write: if request.time < timestamp.date(2026, 4, 26); }
```
- If those are still the deployed rules, they expired on 2026‑04‑26 and every request is now denied.
- If someone extended the date, **anyone on the internet** can read, change or delete every user and item. That includes students' emails and phone numbers.
- **Fix:** write real per-collection rules (see the outline at the end) and deploy them. Check the current rules in Firebase console → Firestore → Rules.

### 2. Nothing stops one user from changing another user's data
These checks exist only in `DonationItem.viewerRole` and the UI. Without rules, any signed-in user can:
- close, un-close or delete someone else's item
- cancel someone else's reservation, or reserve an item while pretending to be another person (`reserved` and `reservedName` are written by the client)
- give an item any rating, rate their own items, or rate the same item many times
- write `ratingSum`, `ratingCount` or `rating` directly on any user document, including their own. This lets people fake reputations.
- **Fix:** rules that check `request.auth.uid` against `userId` or `reserved` for each kind of change. Use `request.resource.data.diff(resource.data).affectedKeys()` to limit which fields each role can modify. The new `ItemService` transactions stop accidental races, but they are **not** a security boundary.

### 3. The "CIS email only" sign-up check can be bypassed
In `AuthService.signUp`:
- `email.contains("@student.cis.edu.hk")` also accepts `x@student.cis.edu.hk.evil.com`.
- The check runs only in the app. Calling the Firebase Auth REST API directly with the public API key skips it.
- Ownership of the email is never verified (`sendEmailVerification` is never called). Someone can sign up as `anyone2027@student.cis.edu.hk` without having that inbox.
- **Fix:** use `hasSuffix`, send verification emails, and enforce in rules: `request.auth.token.email_verified == true && request.auth.token.email.matches('.*@(student\\.)?cis\\.edu\\.hk$')`. If you can, also add a Firebase Auth blocking function, or use Google sign-in restricted to the school's Workspace domain.

## High

### 4. Students' personal data is visible to every user
- `fetchAllUsers()` ("Browse People") downloads **every** user document, including `email` and `phone`. Most users are minors. Under Hong Kong's PDPO, collect and show only what you need.
- **Fix:** keep contact details in a private subcollection (e.g. `users/{uid}/private/contact`) that only the owner can read. Keep a public profile with username, photo and rating only.

### 5. Profile email can be changed to anything
`EditProfileView` writes a new `email` to Firestore without changing or verifying the Firebase Auth email. A user can show `principal@cis.edu.hk` on their profile.
- **Fix:** don't allow editing `email` in Firestore. If you show an email, take it from the Auth token.

### 6. Image URLs can point anywhere
`itemImageUrl` and `profileImageUrl` are written by the client and loaded by every viewer through `AsyncImage`. Someone can set them to any external URL, e.g. a tracking pixel that logs viewers' IP addresses, or inappropriate content.
- **Fix:** in the rules, require these URLs to start with your own bucket's `https://firebasestorage.googleapis.com/v0/b/<bucket>/` prefix.

### 7. Storage rules are unknown, and uploads are unlimited
`StorageService` uploads to `items/` and `profile/`. The app does not limit file size or type, and old profile photos are never deleted.
- **Fix:** Storage rules should require sign-in, `request.resource.size < 5 * 1024 * 1024` and `request.resource.contentType.matches('image/.*')`, and use paths like `profile/{uid}/…` so users can only write their own folder.

## Medium

8. **API key and App Check.** `GoogleService-Info.plist` is committed. Firebase API keys are not secret, but restrict the key to the iOS bundle ID in Google Cloud console and turn on **Firebase App Check (App Attest)** so only your real app can call your backend.
9. **Abuse and cost.** Search, category and year filters download the whole `items` collection every time, which costs money as the app grows. Users can reserve every item, and there is no rate limiting. Use server-side `where` queries, and limit how many active reservations one user can have.
10. **No reporting or blocking.** In an app for school students, users have no way to report inappropriate items or users, and nothing moderates the images.
11. **Weak passwords.** The app only requires 6 characters. Raise this in Firebase Auth → Settings → Password policy. Also turn on **email enumeration protection**.
12. **Username is copied onto items.** `username` and `reservedName` are copied into item documents by the client, so they can be spoofed and go stale when a user renames. Rules should check that they match the writer's profile, or the app should look them up instead.
13. **The privacy policy doesn't match the app.** It says the app collects location and payment details, which it doesn't. It also doesn't mention that phone numbers and emails are visible to other students. Update it.

## Outline of rules to start from (Firestore)
```
rules_version = '2';
service cloud.firestore {
  match /databases/{db}/documents {
    function signedIn() { return request.auth != null && request.auth.token.email_verified; }
    function changed() { return request.resource.data.diff(resource.data).affectedKeys(); }

    match /users/{uid} {
      allow read: if signedIn();
      allow create: if signedIn() && request.auth.uid == uid;
      allow update: if signedIn() && request.auth.uid == uid
        && !changed().hasAny(['rating', 'ratingSum', 'ratingCount', 'email', 'userId']);
    }

    match /items/{itemId} {
      allow read: if signedIn();
      allow create: if signedIn() && request.resource.data.userId == request.auth.uid
        && request.resource.data.closed == false && !('rating' in request.resource.data);
      // owner: close it
      allow update: if signedIn() && resource.data.userId == request.auth.uid
        && changed().hasOnly(['closed']) && request.resource.data.closed == true;
      // someone else: reserve an open, unreserved item
      allow update: if signedIn() && resource.data.userId != request.auth.uid
        && resource.data.closed == false && !('reserved' in resource.data)
        && changed().hasOnly(['reserved', 'reservedName'])
        && request.resource.data.reserved == request.auth.uid;
      // reserver: cancel while open
      allow update: if signedIn() && resource.data.reserved == request.auth.uid
        && resource.data.closed == false && changed().hasOnly(['reserved', 'reservedName'])
        && !('reserved' in request.resource.data);
      // reserver: rate once, after close
      allow update: if signedIn() && resource.data.reserved == request.auth.uid
        && resource.data.closed == true && !('rating' in resource.data)
        && changed().hasOnly(['rating'])
        && request.resource.data.rating is int
        && request.resource.data.rating >= 1 && request.resource.data.rating <= 5;
      allow delete: if signedIn() && resource.data.userId == request.auth.uid;
    }
  }
}
```
With these rules, the app's best-effort update of the owner's `ratingSum` is refused, and the app handles that already. Profile screens now work out the rating from the rated items. If you want an aggregate on the user document, update it from a Cloud Function.
