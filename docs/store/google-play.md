# Google Play: what to enter in Play Console

Drafts for the forms in Play Console, so they can be pasted in. The store
texts, icon and screenshots are in `fastlane/metadata/android/en-US/`, shared
with F-Droid.

## Store listing

| Field | Value |
| --- | --- |
| App name | Kancil (from `title.txt`) |
| Short description | `short_description.txt` |
| Full description | `full_description.txt` (Play shows the HTML tags `<b>`, `<p>`, `<ul>` and `<li>` as formatting) |
| App icon | `images/icon.png`, 512 x 512 |
| Feature graphic | `images/featureGraphic.png`, 1024 x 500 |
| Phone screenshots | `docs/store/play-screenshots/play-1.png` to `play-7.png`, 1080 x 1920 with a caption above each. The F-Droid screenshots are too tall for Play, which allows at most 2:1 |
| Tablet screenshots | optional: Play shows a tablet section only with 7-inch and 10-inch screenshots. Kancil works on tablets, so these are worth making |
| App category | Productivity |
| Contact email | yours (required, shown publicly) |
| Privacy policy | https://github.com/theoholl/kancil-notes/blob/main/PRIVACY.md |

## App content

| Form | Answer |
| --- | --- |
| Privacy policy | The URL above |
| Ads | No, the app has no ads |
| App access | All functionality is available without special access (no login) |
| Content rating | Questionnaire category "Reference, News, or Educational" or "All other app types"; answer No to every content question. A note app with no user-to-user communication inside the app usually rates Everyone / PEGI 3 |
| Target audience | 13 and over is the simplest choice; choosing under 13 adds Families policy checks |
| News app | No |
| Health apps, financial features, government app | No |
| Data safety | See below |

## Data safety

Kancil keeps all data on the device and its release build has no internet
permission, so nothing is collected or shared in Google's sense (data sent
off the device).

| Question | Answer |
| --- | --- |
| Does your app collect or share any of the required user data types? | **No** |
| Is all of the user data collected by your app encrypted in transit? | Not asked when nothing is collected |
| Do you provide a way for users to request that their data is deleted? | Not asked when nothing is collected |

Google counts data as "collected" only when it leaves the device. Pictures
the user adds, notes they share through the share sheet and backups they
save with the file picker are the user's own actions with Android's
system features, so they are not collection.
