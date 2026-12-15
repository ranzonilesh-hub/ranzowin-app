# arena_app

A new Flutter project.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Learn Flutter](https://docs.flutter.dev/get-started/learn-flutter)
- [Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Flutter learning resources](https://docs.flutter.dev/reference/learning-resources)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.

## Firestore list queries

Tournament list screens read the first 100 documents in document-ID order and
load additional matches via cursor pagination (`startAfter`) only when requested.
On the web client, the `tournaments` listener only runs on the Matches screen or
when the Admin panel is open. Status is normalized in the clients rather than
filtered in Firestore so legacy status spellings are not silently excluded.
Wallet histories keep the latest 50 records live (ordered by `createdAt`) and
load older records via cursor pagination (`startAfter`); transaction, deposit,
and withdrawal history documents are expected to contain `createdAt`.
Admin ban and report queues load 50 (web) or 100 (app) records at a time with
cursor pagination and expect `bannedAt` and `createdAt`, respectively. Pending
deposit and withdrawal queues are bounded (`50` on web, `100` in app), and the
Rank leaderboard `collectionGroup('entries')` query is bounded to `500` records.
`firestore.indexes.json` declares the composite indexes for `uid` ascending
and `createdAt` descending in `wallet_transactions`, `deposit_requests`, and
`withdraw_requests`. Deploying the updated rules and indexes is required for
Firebase to apply them.
