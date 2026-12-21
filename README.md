# SkillDex

An unofficial Android app for browsing AI agent skills listed on [skills.sh](https://www.skills.sh). Skill content belongs to its authors under the licenses in their source repositories.

- `backend/` – Node.js + Express service that fetches skill data from skills.sh on demand (no database, in-memory cache). Deployed on Railway.
- `app/` – Flutter Android app: skill list with search, leaderboard views and topic filters, skill details, and a copy-install-command button.
- `assets/` – logo and cover artwork.

## Backend

```sh
cd backend
npm install
npm start            # http://localhost:3000
railway up           # deploy
```

Endpoints: `/api/skills?view=all-time|trending|hot&page=N`, `/api/search?q=`, `/api/topics`, `/api/topics/:slug`, `/api/skill/{source}/{skill}`.

## App

```sh
cd app
flutter build apk --release --dart-define=API_BASE_URL=https://<backend-host>
```

Without `--dart-define`, the app uses the deployed Railway backend.
